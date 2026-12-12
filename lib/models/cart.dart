import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CartLine {
  final String name;
  final double price;
  int qty;

  CartLine({required this.name, required this.price, this.qty = 1});

  double get total => price * qty;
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

  void add(String name, double price, {int qty = 1}) {
    final i = _lines.indexWhere((l) => l.name == name);
    if (i >= 0) {
      _lines[i].qty += qty;
    } else {
      _lines.add(CartLine(name: name, price: price, qty: qty));
    }
    _persist();
    notifyListeners();
  }

  void setQty(String name, int qty) {
    final i = _lines.indexWhere((l) => l.name == name);
    if (i < 0) return;
    if (qty <= 0) {
      _lines.removeAt(i);
    } else {
      _lines[i].qty = qty;
    }
    _persist();
    notifyListeners();
  }

  void remove(String name) {
    _lines.removeWhere((l) => l.name == name);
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
        'lines': [
          for (final line in _lines)
            {'name': line.name, 'price': line.price, 'qty': line.qty},
        ],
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
              name: '${item['name'] ?? ''}',
              price: (item['price'] as num?)?.toDouble() ?? 0,
              qty: (item['qty'] as num?)?.toInt() ?? 1,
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
