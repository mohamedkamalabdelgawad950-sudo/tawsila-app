import 'package:flutter/foundation.dart';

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

  String? storeId;
  String storeName = '';
  double deliveryFee = 0;

  final List<CartLine> _lines = [];

  List<CartLine> get lines => List.unmodifiable(_lines);
  bool get isEmpty => _lines.isEmpty;
  int get count => _lines.fold(0, (s, l) => s + l.qty);
  double get subtotal => _lines.fold(0.0, (s, l) => s + l.total);
  double get total => subtotal + deliveryFee;

  int qtyOf(String name) =>
      _lines.where((l) => l.name == name).fold(0, (s, l) => s + l.qty);

  bool isSameStore(String id) => storeId == null || storeId == id;

  void startStore(String id, String name, double fee) {
    storeId = id;
    storeName = name;
    deliveryFee = fee;
  }

  void add(String name, double price, {int qty = 1}) {
    final i = _lines.indexWhere((l) => l.name == name);
    if (i >= 0) {
      _lines[i].qty += qty;
    } else {
      _lines.add(CartLine(name: name, price: price, qty: qty));
    }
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
    notifyListeners();
  }

  void remove(String name) {
    _lines.removeWhere((l) => l.name == name);
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    storeId = null;
    storeName = '';
    deliveryFee = 0;
    notifyListeners();
  }
}
