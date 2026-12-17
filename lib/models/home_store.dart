import 'dart:math' as math;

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

  /// مواعيد العمل زي ما هي في الداتابيز: "09:00:00"، أو null لو مش متحددة.
  final String? openTime;
  final String? closeTime;

  /// لما تكون شغالة، المواعيد هي اللي بتحدد المتجر مفتوح ولا لأ.
  /// لما تكون مقفولة، المتجر مفتوح طول ما هو ظاهر في التطبيق.
  final bool autoHours;

  /// المسافة من العميل بالكيلومتر، وبتتحسب بس لما يطلب ترتيب «الأقرب».
  /// null معناها إن المتجر ملوش مكان على الخريطة أو إننا لسه محسبناهاش.
  final double? distanceKm;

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
    this.openTime,
    this.closeTime,
    this.autoHours = false,
    this.distanceKm,
  });

  /// وقت التوصيل زي ما هو في الداتابيز، وفاضي لو مش متحدد.
  String get deliveryTime {
    final min = deliveryMinMinutes;
    final max = deliveryMaxMinutes;
    if (min == null || max == null) return '';
    return '$min-$max د';
  }

  factory HomeStore.fromRow(Map<String, dynamic> row) {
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
      openTime: row['open_time'] is String ? row['open_time'] as String : null,
      closeTime: row['close_time'] is String ? row['close_time'] as String : null,
      autoHours: row['auto_hours'] == true,
      icon: iconForCategory(category),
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
        'open_time': openTime,
        'close_time': closeTime,
        'auto_hours': autoHours,
      };

  /// التقييم بيتعرض بس لما يكون فيه تقييمات حقيقية؛ غير كده بنكتب "جديد"
  /// بدل "0 نجمة" اللي بتخلي المتجر يبان مكسور.
  bool get hasRating => rating > 0;

  /// المتجر عنده موقع محدد؟ لو لأ، التوصيل بيرجع لرسوم المتجر الثابتة.
  bool get hasLocation => latitude != null && longitude != null;

  /// نسخة من المتجر ومعاها المسافة، عشان الكارت يعرضها من غير ما نغيّر
  /// الكائن الأصلي اللي جاي من الداتابيز.
  HomeStore withDistance(double? km) => HomeStore(
        id: id,
        name: name,
        category: category,
        emoji: emoji,
        rating: rating,
        deliveryFee: deliveryFee,
        icon: icon,
        deliveryMinMinutes: deliveryMinMinutes,
        deliveryMaxMinutes: deliveryMaxMinutes,
        latitude: latitude,
        longitude: longitude,
        openTime: openTime,
        closeTime: closeTime,
        autoHours: autoHours,
        distanceKm: km,
      );

  /// المسافة بالكيلومتر من نقطة (خط مستقيم على سطح الأرض).
  /// null لو المتجر ملوش إحداثيات.
  double? distanceKmFrom(double lat, double lng) {
    if (latitude == null || longitude == null) return null;
    return haversineKm(lat, lng, latitude!, longitude!);
  }

  /// المتجر بيستقبل طلبات في الدقيقة دي من اليوم؟
  ///
  /// نفس شرط place_order: المواعيد بتتحكم بس لما auto_hours شغال، وغير
  /// كده المتجر مفتوح طول ما هو ظاهر.
  bool isOpenAt(int minutesOfDay) =>
      !autoHours || storeHoursOpen(openTime, closeTime, minutesOfDay);

  /// عنده وقت توصيل متحدد؟ اللي مالوش وقت مينفعش يتحسب في ترتيب «الأسرع».
  bool get hasDeliveryTime => deliveryMaxMinutes != null;

  /// مفتاح ترتيب «الأسرع»: أقل وقت توصيل الأول، واللي مالوش وقت في الآخر.
  int get deliverySortKey => deliveryMaxMinutes ?? (1 << 20);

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

/// قاعدة مواعيد المتجر، منقولة حرف بحرف من الدالة اللي على السيرفر
/// (public.store_in_hours) عشان الفلتر مايعرضش متجر مفتوح والسيرفر يرفض
/// الطلب بعدها:
/// - مفيش مواعيد: مفتوح.
/// - نفس وقت الفتح والقفل: مفتوح ٢٤ ساعة.
/// - الفترة اللي بتعدّي نص الليل (٢٢:٠٠ → ٠٢:٠٠) مدعومة.
/// - وقت القفل نفسه مش داخل الفترة.
bool storeHoursOpen(String? openTime, String? closeTime, int minutesOfDay) {
  final open = minutesOfDayOf(openTime);
  final close = minutesOfDayOf(closeTime);
  if (open == null || close == null) return true;
  if (open == close) return true;
  if (open < close) return minutesOfDay >= open && minutesOfDay < close;
  return minutesOfDay >= open || minutesOfDay < close;
}

/// "09:30:00" -> 570. بيرجّع null لو النص مش وقت صالح.
int? minutesOfDayOf(String? value) {
  if (value == null) return null;
  final parts = value.trim().split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  if (h < 0 || h > 23 || m < 0 || m > 59) return null;
  return h * 60 + m;
}

/// دقايق اليوم دلوقتي بساعة الجهاز. المتجر والسيرفر بيتكلموا بتوقيت
/// القاهرة، والعميل هنا في مصر فساعة موبايله هي هي.
int minutesOfDayNow() {
  final now = DateTime.now();
  return now.hour * 60 + now.minute;
}

/// فلاتر قائمة المتاجر: مفتوح دلوقتي، توصيل مجاني، والأسرع.
/// دالة نضيفة من غير واجهة عشان تتختبر لوحدها.
List<HomeStore> filterStores(
  List<HomeStore> stores, {
  bool openNowOnly = false,
  bool freeDeliveryOnly = false,
  bool fastest = false,
  bool nearest = false,
  double? nearLat,
  double? nearLng,
  required int minutesOfDay,
}) {
  var out = stores.where((s) {
    if (openNowOnly && !s.isOpenAt(minutesOfDay)) return false;
    if (freeDeliveryOnly && s.deliveryFee > 0) return false;
    return true;
  }).toList();

  // «الأقرب» بيغلب «الأسرع»: الاتنين ترتيب، واللي العميل داس عليه آخر
  // مرة هو اللي بيسأل عنه، ومش منطقي نرتب مرتين.
  if (nearest && nearLat != null && nearLng != null) {
    out = [
      for (final s in out) s.withDistance(s.distanceKmFrom(nearLat, nearLng)),
    ];
    out.sort((a, b) {
      final da = a.distanceKm ?? double.infinity;
      final db = b.distanceKm ?? double.infinity;
      final byDistance = da.compareTo(db);
      if (byDistance != 0) return byDistance;
      return a.name.compareTo(b.name);
    });
    return out;
  }

  if (!fastest) return out;
  out.sort((a, b) {
    final byTime = a.deliverySortKey.compareTo(b.deliverySortKey);
    if (byTime != 0) return byTime;
    return a.name.compareTo(b.name);
  });
  return out;
}

/// المسافة بين نقطتين بالكيلومتر، بنصف قطر الأرض ٦٣٧١ كم.
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const earthKm = 6371.0;
  final dLat = _rad(lat2 - lat1);
  final dLng = _rad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) * math.cos(_rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthKm * math.asin(math.sqrt(a.toDouble()));
}

double _rad(double deg) => deg * math.pi / 180;

/// مسافة مقروءة للعميل: أقل من كيلومتر بالمتر، وغيره بكم واحد عشر.
String distanceLabel(double km) {
  if (km < 1) return '${(km * 1000).round()} م';
  return '${km.toStringAsFixed(1)} كم';
}
