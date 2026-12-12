/// صنف واحد في منيو المتجر.
/// نفس أعمدة جدول `menu_items` على Supabase: name, description, price,
/// category, available (والسعر بالجنيه المصري).
class MenuItem {
  final String name;
  final String description;
  final double price;
  final String category;
  final bool available;

  const MenuItem({
    required this.name,
    required this.price,
    this.description = '',
    this.category = '',
    this.available = true,
  });
}
