/// صنف واحد في منيو المتجر، من جدول `menu_items` على Supabase.
class MenuItem {
  /// معرّف الصنف في الداتابيز. المفضلة بتتحفظ بيه، عشان لو الاسم اتغير
  /// الصنف يفضل هو هو.
  final String id;
  final String name;
  final String description;
  final double price;
  final String category;
  final bool available;
  final String imageUrl;

  const MenuItem({
    required this.name,
    this.id = '',
    required this.price,
    this.description = '',
    this.category = '',
    this.available = true,
    this.imageUrl = '',
  });

  factory MenuItem.fromRow(Map<String, dynamic> row) => MenuItem(
        id: '${row['id'] ?? ''}',
        name: '${row['name'] ?? ''}',
        price: (row['price'] as num?)?.toDouble() ?? 0,
        description: '${row['description'] ?? ''}',
        category: '${row['category'] ?? ''}',
        available: row['available'] != false,
        imageUrl: row['image_url'] is String ? row['image_url'] as String : '',
      );
}
