/// حجم أو إضافة على الصنف، بسعرها من جدول `menu_item_variants` أو
/// `menu_item_addons`. السعر ده للعرض بس؛ السيرفر بيحسبه تاني وقت الطلب.
class MenuOption {
  final String id;
  final String name;
  final double price;

  const MenuOption({this.id = '', required this.name, this.price = 0});

  factory MenuOption.fromRow(Map<String, dynamic> row) => MenuOption(
        id: '${row['id'] ?? ''}',
        name: '${row['name'] ?? ''}',
        price: (row['price'] as num?)?.toDouble() ?? 0,
      );
}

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

  /// الأحجام المتاحة (واحد بس بيتختار)، والإضافات (أي عدد).
  final List<MenuOption> variants;
  final List<MenuOption> addons;

  const MenuItem({
    required this.name,
    this.id = '',
    required this.price,
    this.description = '',
    this.category = '',
    this.available = true,
    this.imageUrl = '',
    this.variants = const [],
    this.addons = const [],
  });

  /// الصنف ده محتاج اختيار قبل ما يتحط في السلة؟
  bool get hasOptions => variants.isNotEmpty || addons.isNotEmpty;

  /// سعر الوحدة لو العميل اختار حجم وإضافات معيّنة.
  double unitPrice({String? variant, List<String> addons = const []}) {
    var price = this.price;
    if (variant != null) {
      for (final v in variants) {
        if (v.name == variant) {
          price = v.price;
          break;
        }
      }
    }
    for (final a in addons) {
      for (final option in this.addons) {
        if (option.name == a) {
          price += option.price;
          break;
        }
      }
    }
    return price;
  }

  factory MenuItem.fromRow(Map<String, dynamic> row) => MenuItem(
        id: '${row['id'] ?? ''}',
        name: '${row['name'] ?? ''}',
        price: (row['price'] as num?)?.toDouble() ?? 0,
        description: '${row['description'] ?? ''}',
        category: '${row['category'] ?? ''}',
        available: row['available'] != false,
        imageUrl: row['image_url'] is String ? row['image_url'] as String : '',
        variants: [
          for (final v in (row['variants'] as List? ?? const []))
            if (v is Map) MenuOption.fromRow(Map<String, dynamic>.from(v)),
        ],
        addons: [
          for (final a in (row['addons'] as List? ?? const []))
            if (a is Map) MenuOption.fromRow(Map<String, dynamic>.from(a)),
        ],
      );
}
