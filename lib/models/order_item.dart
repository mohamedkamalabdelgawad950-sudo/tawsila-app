/// صنف جوه طلب، زي ما هو متخزن في عمود `items` في جدول `orders`.
class OrderItem {
  final String name;
  final double price;
  final int qty;

  /// الحجم اللي اتطلب، والإضافات اللي كانت عليه.
  final String? variant;
  final List<String> addons;

  /// ملاحظة العميل على الصنف وقت الطلب، زي «من غير بصل».
  final String? note;

  const OrderItem({
    required this.name,
    this.price = 0,
    this.qty = 1,
    this.variant,
    this.addons = const [],
    this.note,
  });

  /// اللي بيتعرض تحت اسم الصنف في شاشة الطلب.
  String get optionsLabel {
    final parts = <String>[
      if (variant != null && variant!.isNotEmpty) variant!,
      ...addons,
    ];
    return parts.join(' + ');
  }

  /// الملاحظة جاهزة للعرض، فاضية لو مفيش.
  String get noteLabel => (note ?? '').trim();

  factory OrderItem.fromRow(Map<String, dynamic> row) => OrderItem(
        name: '${row['name'] ?? ''}',
        price: (row['price'] as num?)?.toDouble() ?? 0,
        qty: (row['qty'] as num?)?.toInt() ?? 1,
        variant: row['variant'] is String && (row['variant'] as String).isNotEmpty
            ? row['variant'] as String
            : null,
        note: row['note'] is String && (row['note'] as String).trim().isNotEmpty
            ? (row['note'] as String).trim()
            : null,
        // السيرفر بيخزن الإضافات كـ{name, price}، والتطبيق بيبعت الأسماء بس.
        // بنقرا الشكلين عشان الطلبات القديمة والجديدة تشتغل.
        addons: [
          for (final a in (row['addons'] as List? ?? const []))
            if (a is String && a.isNotEmpty)
              a
            else if (a is Map && '${a['name'] ?? ''}'.isNotEmpty)
              '${a['name']}',
        ],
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
