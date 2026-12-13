import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import 'home_store.dart';
import 'menu_item.dart';

/// متجر محفوظ في المفضلة. بنحفظ صف المتجر زي ما هو في الداتابيز وقت الحفظ،
/// عشان شاشة المفضلة تعرضه وتفتحه من غير ما تستنى الشبكة.
class FavoriteStore {
  final Map<String, dynamic> storeRow;
  final DateTime addedAt;

  FavoriteStore({required this.storeRow, required this.addedAt});

  String get id => '${storeRow['id'] ?? ''}';
  String get name => '${storeRow['name'] ?? ''}';
  String get emoji => '${storeRow['emoji'] ?? ''}';
  String get category => '${storeRow['category'] ?? ''}';
  double get deliveryFee =>
      (storeRow['delivery_fee'] as num?)?.toDouble() ?? 0;

  /// المتجر بالشكل اللي شاشة المتجر بتستناه.
  HomeStore get store => HomeStore.fromRow(storeRow);

  Map<String, dynamic> toJson() => {
        'store': storeRow,
        'added_at': addedAt.toIso8601String(),
      };

  factory FavoriteStore.fromJson(Map<String, dynamic> json) => FavoriteStore(
        storeRow: _row(json['store']),
        addedAt: _date(json['added_at']),
      );
}

/// صنف محفوظ في المفضلة، ومعاه متجره عشان العميل يفتحه على طول.
class FavoriteProduct {
  final Map<String, dynamic> storeRow;
  final String productId;
  final String name;
  final double price;
  final String imageUrl;
  final DateTime addedAt;

  FavoriteProduct({
    required this.storeRow,
    required this.productId,
    required this.name,
    required this.price,
    required this.imageUrl,
    required this.addedAt,
  });

  String get storeId => '${storeRow['id'] ?? ''}';
  String get storeName => '${storeRow['name'] ?? ''}';
  HomeStore get store => HomeStore.fromRow(storeRow);

  Map<String, dynamic> toJson() => {
        'store': storeRow,
        'product_id': productId,
        'name': name,
        'price': price,
        'image_url': imageUrl,
        'added_at': addedAt.toIso8601String(),
      };

  factory FavoriteProduct.fromJson(Map<String, dynamic> json) =>
      FavoriteProduct(
        storeRow: _row(json['store']),
        productId: '${json['product_id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        price: (json['price'] as num?)?.toDouble() ?? 0,
        imageUrl: '${json['image_url'] ?? ''}',
        addedAt: _date(json['added_at']),
      );
}

/// مفضلة العميل: متاجر وأصناف.
///
/// المفضلة بتتحفظ على الجهاز على طول (عشان تشتغل من غير نت)، وبتتزامن مع
/// حساب العميل على السيرفر في جدول `favorites`. لو الجدول لسه مش متفعّل أو
/// النت وقع، كل حاجة بتفضل شغالة على الجهاز، والعمليات اللي ما وصلتش بتتبعت
/// أول ما التزامن ينجح.
class Favorites extends ChangeNotifier {
  Favorites._();
  static final Favorites instance = Favorites._();

  static const String _prefsPrefix = 'td_favorites';

  final List<FavoriteStore> _stores = [];
  final List<FavoriteProduct> _products = [];

  /// العمليات اللي لسه ما وصلتش للسيرفر. بنسيب آخر عملية بس لكل متجر/صنف.
  final List<Map<String, dynamic>> _pending = [];

  bool _serverReady = false;
  bool _syncing = false;
  String _prefsKey = '${_prefsPrefix}_guest';

  List<FavoriteStore> get stores => List.unmodifiable(_stores);
  List<FavoriteProduct> get products => List.unmodifiable(_products);
  int get count => _stores.length + _products.length;
  bool get isEmpty => count == 0;

  /// المفضلة على الجهاز بس (الجدول مش متفعّل، أو مفيش اتصال بالسيرفر).
  bool get localOnly => !_serverReady;

  bool isStoreSaved(String storeId) =>
      storeId.isNotEmpty && _stores.any((s) => s.id == storeId);

  bool isProductSaved(String productId) =>
      productId.isNotEmpty && _products.any((p) => p.productId == productId);

  /// بنقرأ المحفوظ على الجهاز للحساب الحالي. بتتنادى أول ما التطبيق يفتح،
  /// وبعد تسجيل الدخول أو الخروج.
  Future<void> restore() async {
    final userId = Api.instance.userId;
    _prefsKey = userId == null || userId.isEmpty
        ? '${_prefsPrefix}_guest'
        : '${_prefsPrefix}_$userId';
    _stores.clear();
    _products.clear();
    _pending.clear();
    _serverReady = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw);
        if (data is Map) {
          for (final row in (data['stores'] as List? ?? const [])) {
            if (row is Map) {
              _stores.add(FavoriteStore.fromJson(Map<String, dynamic>.from(row)));
            }
          }
          for (final row in (data['products'] as List? ?? const [])) {
            if (row is Map) {
              _products
                  .add(FavoriteProduct.fromJson(Map<String, dynamic>.from(row)));
            }
          }
          for (final op in (data['pending'] as List? ?? const [])) {
            if (op is Map) _pending.add(Map<String, dynamic>.from(op));
          }
        }
      }
    } catch (_) {
      // ملف محفوظ بايظ: بنبدأ من الأول بدل ما التطبيق يقع.
    }
    if (userId != null && userId.isNotEmpty) {
      await _mergeGuestFavorites();
    }
    notifyListeners();
  }

  /// مفضلة الضيف بتتنقل لحسابه أول ما يسجل دخول، مش بتتمسح.
  Future<void> _mergeGuestFavorites() async {
    const guestKey = '${_prefsPrefix}_guest';
    if (_prefsKey == guestKey) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(guestKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      var added = false;
      for (final row in (data['stores'] as List? ?? const [])) {
        if (row is! Map) continue;
        final fav = FavoriteStore.fromJson(Map<String, dynamic>.from(row));
        if (fav.id.isEmpty || isStoreSaved(fav.id)) continue;
        _stores.add(fav);
        _queue('add', fav.id, null);
        added = true;
      }
      for (final row in (data['products'] as List? ?? const [])) {
        if (row is! Map) continue;
        final fav = FavoriteProduct.fromJson(Map<String, dynamic>.from(row));
        if (fav.productId.isEmpty || isProductSaved(fav.productId)) continue;
        _products.add(fav);
        _queue('add', fav.storeId, fav.productId);
        added = true;
      }
      if (added) {
        await _saveLocal();
        await _pushPending();
      }
      await prefs.remove(guestKey);
    } catch (_) {
      // لو النقل فشل، مفضلة الضيف بتفضل مكانها.
    }
  }

  /// بتحفظ المتجر أو بتشيله. بترجّع true لو المتجر بقى في المفضلة.
  Future<bool> toggleStore(HomeStore store) async {
    if (store.id.isEmpty) return false;
    if (isStoreSaved(store.id)) {
      _stores.removeWhere((s) => s.id == store.id);
      _queue('remove', store.id, null);
    } else {
      _stores.insert(
        0,
        FavoriteStore(storeRow: store.toRow(), addedAt: DateTime.now()),
      );
      _queue('add', store.id, null);
    }
    notifyListeners();
    await _saveLocal();
    await _pushPending();
    return isStoreSaved(store.id);
  }

  /// بتحفظ الصنف أو بتشيله. بترجّع true لو الصنف بقى في المفضلة.
  Future<bool> toggleProduct(HomeStore store, MenuItem item) async {
    if (store.id.isEmpty || item.id.isEmpty) return false;
    if (isProductSaved(item.id)) {
      _products.removeWhere((p) => p.productId == item.id);
      _queue('remove', store.id, item.id);
    } else {
      _products.insert(
        0,
        FavoriteProduct(
          storeRow: store.toRow(),
          productId: item.id,
          name: item.name,
          price: item.price,
          imageUrl: item.imageUrl,
          addedAt: DateTime.now(),
        ),
      );
      _queue('add', store.id, item.id);
    }
    notifyListeners();
    await _saveLocal();
    await _pushPending();
    return isProductSaved(item.id);
  }

  Future<void> removeStore(String storeId) async {
    if (!isStoreSaved(storeId)) return;
    _stores.removeWhere((s) => s.id == storeId);
    _queue('remove', storeId, null);
    notifyListeners();
    await _saveLocal();
    await _pushPending();
  }

  Future<void> removeProduct(String productId) async {
    final found = _products.where((p) => p.productId == productId).toList();
    if (found.isEmpty) return;
    for (final favorite in found) {
      _products.remove(favorite);
      _queue('remove', favorite.storeId, favorite.productId);
    }
    notifyListeners();
    await _saveLocal();
    await _pushPending();
  }

  /// بتزامن المفضلة مع حساب العميل: بتبعت اللي محفوظ على الجهاز، وبعدين
  /// بتقرأ اللي على الحساب عشان تظهر على أي جهاز تاني.
  Future<void> syncWithAccount() async {
    if (_syncing || !Api.instance.isLoggedIn) return;
    _syncing = true;
    try {
      await _pushPending();
      final rows = await Api.instance.fetchFavorites();
      _applyServerRows(rows);
      _serverReady = true;
      await _saveLocal();
    } catch (_) {
      // السيرفر مش متاح أو الجدول لسه مش متفعّل: بنكمل بالمحفوظ على الجهاز.
      _serverReady = false;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  /// آخر عملية لكل متجر/صنف هي اللي تهم؛ اللي قبلها بيتشال.
  void _queue(String op, String storeId, String? productId) {
    _pending.removeWhere(
      (e) => e['store_id'] == storeId && e['product_id'] == productId,
    );
    _pending.add({'op': op, 'store_id': storeId, 'product_id': productId});
    if (_pending.length > 200) _pending.removeAt(0);
  }

  /// بتبعت العمليات المعلّقة للسيرفر لو العميل مسجل دخول.
  Future<void> _pushPending() async {
    if (!Api.instance.isLoggedIn || _pending.isEmpty) return;
    for (final op in List<Map<String, dynamic>>.from(_pending)) {
      try {
        final productId = op['product_id'] as String?;
        if (op['op'] == 'add') {
          await Api.instance.addFavorite(
            storeId: '${op['store_id']}',
            productId: productId,
          );
        } else {
          await Api.instance.removeFavorite(
            storeId: '${op['store_id']}',
            productId: productId,
          );
        }
        _pending.remove(op);
        _serverReady = true;
      } on ApiException catch (e) {
        if (e.status == 409) {
          // الصف موجود على السيرفر خلاص، يعني العملية وصلت.
          _pending.remove(op);
          _serverReady = true;
          continue;
        }
        // جدول المفضلة لسه مش موجود أو مفيش صلاحية: نكمل على الجهاز.
        _serverReady = false;
        break;
      } catch (_) {
        // الشبكة وقعت: بنسيب الباقي للمرة الجاية.
        break;
      }
    }
    await _saveLocal();
  }

  /// صفوف السيرفر هي الأصل بعد التزامن، وبنحوّلها لنفس شكل المحفوظ على الجهاز.
  void _applyServerRows(List<Map<String, dynamic>> rows) {
    final stores = <FavoriteStore>[];
    final products = <FavoriteProduct>[];
    for (final row in rows) {
      final storeRow = _row(row['stores']);
      if (storeRow.isEmpty || '${storeRow['id'] ?? ''}'.isEmpty) continue;
      final addedAt = _date(row['created_at']);
      final productId = '${row['product_id'] ?? ''}';
      if (productId.isEmpty) {
        stores.add(FavoriteStore(storeRow: storeRow, addedAt: addedAt));
        continue;
      }
      final productRow = _row(row['menu_items']);
      products.add(FavoriteProduct(
        storeRow: storeRow,
        productId: productId,
        name: '${productRow['name'] ?? ''}',
        price: (productRow['price'] as num?)?.toDouble() ?? 0,
        imageUrl: '${productRow['image_url'] ?? ''}',
        addedAt: addedAt,
      ));
    }
    _stores
      ..clear()
      ..addAll(stores);
    _products
      ..clear()
      ..addAll(products);
  }

  Future<void> _saveLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'stores': [for (final s in _stores) s.toJson()],
          'products': [for (final p in _products) p.toJson()],
          'pending': _pending,
        }),
      );
    } catch (_) {
      // الحفظ على الجهاز مش حرج؛ المفضلة شغالة في الذاكرة برضه.
    }
  }
}

Map<String, dynamic> _row(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

DateTime _date(Object? value) =>
    DateTime.tryParse('${value ?? ''}') ?? DateTime.now();
