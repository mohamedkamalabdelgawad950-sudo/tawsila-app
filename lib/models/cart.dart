import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CartLine {
  /// معرّف الصنف في المنيو. السيرفر بيحسب السعر منه، مش من الاسم.
  final String id;
  final String name;
  final double price;
  int qty;

  /// الحجم اللي العميل اختاره (لو الصنف ليه أحجام).
  final String? variant;

  /// الإضافات اللي اختارها (أسماء بس، زي ما السيرفر مستنيها).
  final List<String> addons;

  /// ملاحظة العميل على السطر ده، زي «من غير بصل». السيرفر بيقصّها على
  /// ١٢٠ حرف وبيوصلها للمتجر مع الصنف.
  String? note;

  CartLine({
    this.id = '',
    required this.name,
    required this.price,
    this.qty = 1,
    this.variant,
    this.addons = const [],
    this.note,
  });

  /// مفتاح السطر: نفس الصنف بنفس الحجم ونفس الإضافات = نفس السطر.
  String get key =>
      '$id|$name|${variant ?? ''}|${addons.join(',')}|${note ?? ''}';

  /// اللي بيتعرض تحت اسم الصنف في السلة والطلبات.
  String get optionsLabel {
    final parts = <String>[
      if (variant != null && variant!.isNotEmpty) variant!,
      ...addons,
    ];
    return parts.join(' + ');
  }

  /// الملاحظة جاهزة للعرض، فاضية لو مفيش.
  String get noteLabel => (note ?? '').trim();

  double get total => price * qty;

  Map<String, dynamic> toJson() => {
        if (id.isNotEmpty) 'id': id,
        'name': name,
        'price': price,
        'qty': qty,
        if (variant != null) 'variant': variant,
        if (addons.isNotEmpty) 'addons': addons,
        if (noteLabel.isNotEmpty) 'note': noteLabel,
      };
}

/// السلة: أصناف من متجر واحد زي أي تطبيق توصيل.
class Cart extends ChangeNotifier {
  Cart._();
  static final Cart instance = Cart._();

  /// مفتاح حفظ السلة، عشان تفضل زي ما هي لو التطبيق اتقفل أو الصفحة اتعملها
  /// إعادة تحميل.
  static const String _prefsKey = 'td_cart';

  String? storeId;
  String storeName = '';
  double deliveryFee = 0;
  double? storeLat;
  double? storeLng;

  final List<CartLine> _lines = [];

  List<CartLine> get lines => List.unmodifiable(_lines);
  bool get isEmpty => _lines.isEmpty;
  int get count => _lines.fold(0, (s, l) => s + l.qty);
  double get subtotal => _lines.fold(0.0, (s, l) => s + l.total);
  double get total => subtotal + deliveryFee;

  /// كمية الصنف بغض النظر عن الحجم والإضافات (لعرض شاشة المتجر).
  int qtyOf(String name) =>
      _lines.where((l) => l.name == name).fold(0, (s, l) => s + l.qty);

  bool isSameStore(String id) => storeId == null || storeId == id;

  void startStore(String id, String name, double fee,
      {double? lat, double? lng}) {
    storeId = id;
    storeName = name;
    deliveryFee = fee;
    storeLat = lat;
    storeLng = lng;
    _persist();
  }

  void add(String name, double price,
      {String id = '',
      int qty = 1,
      String? variant,
      List<String> addons = const [],
      String? note}) {
    final cleanNote = (note ?? '').trim();
    final key = '$id|$name|${variant ?? ''}|${addons.join(',')}|$cleanNote';
    final i = _lines.indexWhere((l) => l.key == key);
    if (i >= 0) {
      _lines[i].qty += qty;
    } else {
      _lines.add(CartLine(
        id: id,
        name: name,
        price: price,
        qty: qty,
        variant: variant,
        addons: List<String>.unmodifiable(addons),
        note: cleanNote.isEmpty ? null : cleanNote,
      ));
    }
    _persist();
    notifyListeners();
  }

  /// بياخد مفتاح السطر (name|variant|addons) أو اسم الصنف زي الأول.
  void setQty(String keyOrName, int qty) {
    final i = _lines.indexWhere(
        (l) => l.key == keyOrName || l.name == keyOrName);
    if (i < 0) return;
    if (qty <= 0) {
      _lines.removeAt(i);
    } else {
      _lines[i].qty = qty;
    }
    _persist();
    notifyListeners();
  }

  /// بيغيّر ملاحظة سطر في السلة. فاضي أو null = بيشيلها.
  void setNote(String keyOrName, String? note) {
    final i = _lines.indexWhere(
        (l) => l.key == keyOrName || l.name == keyOrName);
    if (i < 0) return;
    final clean = (note ?? '').trim();
    _lines[i].note = clean.isEmpty ? null : clean;
    _persist();
    notifyListeners();
  }

  void remove(String keyOrName) {
    _lines.removeWhere(
        (l) => l.key == keyOrName || l.name == keyOrName);
    _persist();
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    storeId = null;
    storeName = '';
    deliveryFee = 0;
    storeLat = null;
    storeLng = null;
    _persist();
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
        'store_id': storeId,
        'store_name': storeName,
        'delivery_fee': deliveryFee,
        'store_lat': storeLat,
        'store_lng': storeLng,
        'lines': [for (final line in _lines) line.toJson()],
      };

  /// استرجاع السلة اللي كانت محفوظة من آخر مرة.
  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final lines = <CartLine>[
        for (final item in (data['lines'] as List? ?? const []))
          if (item is Map)
            CartLine(
              id: '${item['id'] ?? ''}',
              name: '${item['name'] ?? ''}',
              price: (item['price'] as num?)?.toDouble() ?? 0,
              qty: (item['qty'] as num?)?.toInt() ?? 1,
              variant: item['variant'] is String &&
                      (item['variant'] as String).isNotEmpty
                  ? item['variant'] as String
                  : null,
              addons: [
                for (final a in (item['addons'] as List? ?? const []))
                  if (a is String && a.isNotEmpty) a,
              ],
              note: item['note'] is String &&
                      (item['note'] as String).trim().isNotEmpty
                  ? (item['note'] as String).trim()
                  : null,
            ),
      ];
      if (lines.isEmpty) return;
      _lines
        ..clear()
        ..addAll(lines);
      storeId = data['store_id'] as String?;
      storeName = '${data['store_name'] ?? ''}';
      deliveryFee = (data['delivery_fee'] as num?)?.toDouble() ?? 0;
      storeLat = (data['store_lat'] as num?)?.toDouble();
      storeLng = (data['store_lng'] as num?)?.toDouble();
      notifyListeners();
    } catch (_) {
      // سلة محفوظة بايظة: بنبدأ من الأول بدل ما التطبيق يقع.
    }
  }

  /// الحفظ في الخلفية، من غير ما يعطّل أي زر.
  void _persist() {
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString(_prefsKey, jsonEncode(toJson())))
        .catchError((Object _) => false);
  }
}
