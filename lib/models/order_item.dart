/// صنف جوه طلب، زي ما هو متخزن في عمود `items` في جدول `orders`.
class OrderItem {
  final String name;
  final double price;
  final int qty;

  const OrderItem({required this.name, this.price = 0, this.qty = 1});

  factory OrderItem.fromRow(Map<String, dynamic> row) => OrderItem(
        name: '${row['name'] ?? ''}',
        price: (row['price'] as num?)?.toDouble() ?? 0,
        qty: (row['qty'] as num?)?.toInt() ?? 1,
      );
}

/// أصناف الطلب من صف `orders`. بترجّع فاضي لو الصف مفيهوش أصناف.
List<OrderItem> orderItemsFrom(Map<String, dynamic> order) {
  final raw = order['items'];
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map) OrderItem.fromRow(Map<String, dynamic>.from(row)),
  ].where((item) => item.name.isNotEmpty && item.qty > 0).toList();
}
