import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api.dart';
import 'order_item.dart';

/// صنف بيتكرر في طلبات العميل.
class TopOrderedItem {
  final String name;
  final int count;
  final String storeId;
  final String storeName;
  /// سعر المنيو الحالي. null معناه إننا مش متأكدين منه، وبيتعرض من غيره.
  final double? price;
  final String? imageUrl;

  const TopOrderedItem({
    required this.name,
    required this.count,
    required this.storeId,
    required this.storeName,
    this.price,
    this.imageUrl,
  });

  TopOrderedItem withMenu({
    double? price,
    String? imageUrl,
  }) =>
      TopOrderedItem(
        name: name,
        count: count,
        storeId: storeId,
        storeName: storeName,
        price: price ?? this.price,
        imageUrl: imageUrl ?? this.imageUrl,
      );
}

/// حالات الطلب اللي مش بتتحسب في «الأكثر طلبًا».
const Set<String> kNotCountedStatuses = {
  'cancelled',
  'canceled',
  'rejected',
  'ملغي',
};

/// آخر متجر طلب منه العميل: (المعرّف، الاسم). بيرجّع null لو مفيش طلبات.
({String id, String name})? lastOrderedStore(List<Map<String, dynamic>> orders) {
  for (final order in orders) {
    final status = '${order['status'] ?? ''}'.toLowerCase();
    if (kNotCountedStatuses.contains(status)) continue;
    final id = '${order['store_id'] ?? ''}';
    if (id.isEmpty) continue;
    return (id: id, name: '${order['store_name'] ?? ''}');
  }
  return null;
}

/// الأصناف الأكثر طلبًا من طلبات العميل.
///
/// الترتيب: مجموع الكميات، وبعدين الأحدث. الطلبات الملغية مش بتتحسب.
List<TopOrderedItem> topOrderedItems(
  List<Map<String, dynamic>> orders, {
  int limit = 6,
}) {
  final counts = <String, int>{};
  final storeId = <String, String>{};
  final storeName = <String, String>{};
  final lastSeen = <String, int>{};

  for (var i = 0; i < orders.length; i++) {
    final order = orders[i];
    final status = '${order['status'] ?? ''}'.toLowerCase();
    if (kNotCountedStatuses.contains(status)) continue;
    final id = '${order['store_id'] ?? ''}';
    final name = '${order['store_name'] ?? ''}';
    for (final item in orderItemsFrom(order)) {
      counts[item.name] = (counts[item.name] ?? 0) + item.qty;
      if (!lastSeen.containsKey(item.name)) {
        // الطلبات بترتيب الأحدث، فأول مرة بنشوف الصنف = آخر متجر/سعر.
        lastSeen[item.name] = i;
        storeId[item.name] = id;
        storeName[item.name] = name;
      }
    }
  }

  final names = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      if (byCount != 0) return byCount;
      return lastSeen[a]!.compareTo(lastSeen[b]!);
    });

  return [
    for (final name in names.take(limit))
      TopOrderedItem(
        name: name,
        count: counts[name]!,
        storeId: storeId[name] ?? '',
        storeName: storeName[name] ?? '',
      ),
  ];
}

/// «آخر متجر» و«الأكثر طلبًا» في الرئيسية.
///
/// الحالة (الجارية والمكتملة) محصورة على الحساب النشط من لحظة بدء الطلب، مش
/// بعد ما يرجع. المسح وإعادة الجلب بيتبعتوا من دورة حياة المصادقة
/// ([handleAccountChange])، والواجهة بتقرأ الحالة بس — `build` مابيغيّرش حاجة.
typedef HighlightsOrdersLoader = Future<OrdersPage> Function(int limit);
typedef HighlightsMenuLoader = Future<Map<String, Map<String, dynamic>>>
    Function(List<({String storeId, String name})> items);

class HomeHighlights extends ChangeNotifier {
  HomeHighlights._()
      : _accountOf = _apiAccount,
        _loadOrders = ((limit) => Api.instance.ordersPage(limit: limit)),
        _loadMenu = Api.instance.menuItemsFor {
    // تسجيل الدخول والخروج وتبديل الحساب بيوصلوا من هنا.
    Api.instance.addAccountListener(handleAccountChange);
  }

  /// للاختبارات: مصادر بيانات بديلة وحساب محقون.
  @visibleForTesting
  HomeHighlights.test({
    required HighlightsOrdersLoader orders,
    required HighlightsMenuLoader menu,
    String? Function()? accountOf,
  })  : _accountOf = accountOf ?? _apiAccount,
        _loadOrders = orders,
        _loadMenu = menu;

  static final HomeHighlights instance = HomeHighlights._();

  static String? _apiAccount() => Api.instance.userId;

  final String? Function() _accountOf;
  final HighlightsOrdersLoader _loadOrders;
  final HighlightsMenuLoader _loadMenu;

  static const int _scanLimit = 20;

  /// الحساب اللي الحالة بتاعته. بيتظبط قبل ما الطلب يبدأ، مش بعد ما يرجع.
  String? _accountId;
  String? _lastStoreId;
  String _lastStoreName = '';
  List<TopOrderedItem> _topItems = const [];

  /// اتجابت بيانات للحساب ده (عشان الجلب المتكرر ما يكررش النداء).
  bool _loaded = false;

  /// رقم آخر طلب. أي رد برقم أقدم بيتجاهل.
  int _seq = 0;

  bool loading = false;
  bool _debugLocked = false;

  /// البيانات المخزنة بتاعة الحساب النشط فعلًا.
  bool get _matches => _accountId != null && _accountId == _accountOf();

  String? get lastStoreId => _matches ? _lastStoreId : null;
  String get lastStoreName => _matches ? _lastStoreName : '';
  List<TopOrderedItem> get topItems => _matches ? _topItems : const [];

  bool get hasAnything =>
      _matches && (_lastStoreId != null || _topItems.isNotEmpty);

  /// من دورة حياة المصادقة: تسجيل دخول، خروج، أو تبديل حساب.
  ///
  /// الخروج بيمسح الحالة. الدخول أو التبديل بيمسح حالة الحساب القديم **فورًا**
  /// وبعدها يبدأ جلب للحساب الجديد.
  void handleAccountChange(String? accountId) {
    if (_debugLocked) return;
    if (accountId == null) {
      if (_accountId == null && !loading) return;
      _dropState();
      notifyListeners();
      return;
    }
    if (accountId == _accountId && (_loaded || loading)) return; // نفس الحساب
    _dropState();
    notifyListeners(); // القسم بيختفي قبل ما جلب الحساب الجديد يبدأ
    unawaited(refresh(force: true));
  }

  Future<void> refresh({bool force = false}) async {
    if (_debugLocked) return;
    final account = _accountOf();
    if (account == null) {
      if (_accountId != null) {
        _dropState();
        notifyListeners();
      }
      return;
    }
    // الحالة القديمة بتتمسح قبل ما الطلب يبدأ، مش بعد ما يرجع.
    if (_accountId != account) {
      _dropState();
      notifyListeners();
    }
    // طلب جديد (force) بيسبق اللي شغال: الرد القديم بيتجاهل برقمه.
    if (loading && !force) return;
    if (!force && _loaded) return; // البيانات بتاعة نفس الحساب ومحسوبة

    final token = ++_seq;
    _accountId = account; // الربط بالحساب قبل الطلب
    loading = true;
    notifyListeners();
    try {
      final page = await _loadOrders(_scanLimit);
      if (token != _seq || _accountOf() != account) return; // اتجاوزه حدث

      final store = lastOrderedStore(page.rows);
      var items = topOrderedItems(page.rows);
      if (items.isNotEmpty) {
        final menu = await _loadMenu([
          for (final item in items) (storeId: item.storeId, name: item.name),
        ]);
        if (token != _seq || _accountOf() != account) return;
        items = [
          for (final item in items)
            menu['${item.storeId}|${item.name}'] == null
                ? item
                : item.withMenu(
                    price: (menu['${item.storeId}|${item.name}']!['price'] as num?)
                        ?.toDouble(),
                    imageUrl:
                        '${menu['${item.storeId}|${item.name}']!['image_url'] ?? ''}'
                                .isEmpty
                            ? null
                            : '${menu['${item.storeId}|${item.name}']!['image_url']}',
                  ),
        ];
      }
      if (token != _seq || _accountOf() != account) return;
      _lastStoreId = store?.id;
      _lastStoreName = store?.name ?? '';
      _topItems = items;
      _loaded = true;
    } catch (_) {
      if (token == _seq) {
        _dropState();
        notifyListeners();
      }
    } finally {
      if (token == _seq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void _dropState() {
    _seq++; // أي رد جاي بعد كده بيتجاهل
    _accountId = null;
    _lastStoreId = null;
    _lastStoreName = '';
    _topItems = const [];
    _loaded = false;
    loading = false;
  }

  /// للاختبارات والمعاينة بس.
  @visibleForTesting
  void debugSet({
    String? accountId,
    String? lastStoreId,
    String lastStoreName = '',
    List<TopOrderedItem> topItems = const [],
  }) {
    _debugLocked = true;
    _accountId = accountId;
    _lastStoreId = lastStoreId;
    _lastStoreName = lastStoreName;
    _topItems = topItems;
    notifyListeners();
  }
}
