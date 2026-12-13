import 'package:flutter/material.dart';

/// متجر زي ما هو في جدول `stores` على Supabase.
class HomeStore {
  final String id;
  final String name;
  final String category;
  final String emoji;
  final double rating;
  final double deliveryFee;
  final int? deliveryMinMinutes;
  final int? deliveryMaxMinutes;
  final double? latitude;
  final double? longitude;
  final IconData icon;
  final List<String> productNames;

  const HomeStore({
    required this.id,
    required this.name,
    required this.category,
    required this.emoji,
    required this.rating,
    required this.deliveryFee,
    required this.icon,
    this.deliveryMinMinutes,
    this.deliveryMaxMinutes,
    this.latitude,
    this.longitude,
    this.productNames = const [],
  });

  /// وقت التوصيل زي ما هو في الداتابيز، وفاضي لو مش متحدد.
  String get deliveryTime {
    final min = deliveryMinMinutes;
    final max = deliveryMaxMinutes;
    if (min == null || max == null) return '';
    return '$min-$max د';
  }

  factory HomeStore.fromRow(Map<String, dynamic> row,
      {List<String> productNames = const []}) {
    final category = '${row['category'] ?? ''}';
    return HomeStore(
      id: '${row['id'] ?? ''}',
      name: '${row['name'] ?? ''}',
      category: category,
      emoji: '${row['emoji'] ?? ''}',
      rating: (row['rating'] as num?)?.toDouble() ?? 0,
      deliveryFee: (row['delivery_fee'] as num?)?.toDouble() ?? 0,
      deliveryMinMinutes: (row['delivery_min_minutes'] as num?)?.toInt(),
      deliveryMaxMinutes: (row['delivery_max_minutes'] as num?)?.toInt(),
      latitude: (row['latitude'] as num?)?.toDouble(),
      longitude: (row['longitude'] as num?)?.toDouble(),
      icon: iconForCategory(category),
      productNames: productNames,
    );
  }

  /// صف المتجر بنفس أسماء أعمدة الداتابيز، عشان يتحفظ في المفضلة ويتقرأ
  /// تاني بـ`HomeStore.fromRow`.
  Map<String, dynamic> toRow() => {
        'id': id,
        'name': name,
        'category': category,
        'emoji': emoji,
        'rating': rating,
        'delivery_fee': deliveryFee,
        'delivery_min_minutes': deliveryMinMinutes,
        'delivery_max_minutes': deliveryMaxMinutes,
        'latitude': latitude,
        'longitude': longitude,
      };

  /// التقييم بيتعرض بس لما يكون فيه تقييمات حقيقية؛ غير كده بنكتب "جديد"
  /// بدل "0 نجمة" اللي بتخلي المتجر يبان مكسور.
  bool get hasRating => rating > 0;

  /// المتجر عنده موقع محدد؟ لو لأ، التوصيل بيرجع لرسوم المتجر الثابتة.
  bool get hasLocation => latitude != null && longitude != null;

  String get ratingText {
    final s = rating.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }
}

IconData iconForCategory(String category) {
  switch (category) {
    case 'مطاعم':
      return Icons.restaurant;
    case 'برجر':
      return Icons.lunch_dining;
    case 'كافيه':
      return Icons.local_cafe;
    case 'حلويات':
      return Icons.cake;
    case 'مشويات':
      return Icons.kebab_dining;
    case 'سوبر ماركت':
      return Icons.shopping_cart;
    case 'صيدلية':
      return Icons.local_pharmacy;
    default:
      return Icons.storefront;
  }
}

class HomeCategory {
  final String key;
  final String label;
  final IconData icon;

  const HomeCategory({
    required this.key,
    required this.label,
    required this.icon,
  });
}
