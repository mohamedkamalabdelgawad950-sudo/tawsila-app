/// صنف واحد في منيو المتجر، من جدول `menu_items` على Supabase.
class MenuItem {
  final String name;
  final String description;
  final double price;
  final String category;
  final bool available;
  final String imageUrl;

  const MenuItem({
    required this.name,
    required this.price,
    this.description = '',
    this.category = '',
    this.available = true,
    this.imageUrl = '',
  });

  factory MenuItem.fromRow(Map<String, dynamic> row) => MenuItem(
        name: '${row['name'] ?? ''}',
        price: (row['price'] as num?)?.toDouble() ?? 0,
        description: '${row['description'] ?? ''}',
        category: '${row['category'] ?? ''}',
        available: row['available'] != false,
        imageUrl: row['image_url'] is String ? row['image_url'] as String : '',
      );
}
