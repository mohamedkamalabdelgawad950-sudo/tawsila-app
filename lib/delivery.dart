import 'dart:math' as math;

/// المسافة بالكيلومتر بين نقطتين على سطح الأرض (هافرسين).
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const earthKm = 6371.0;
  final dLat = _rad(lat2 - lat1);
  final dLng = _rad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  final c = 2 * math.asin(math.min(1.0, math.sqrt(a.toDouble())));
  // بنقرب لرقمين عشريين زي ما السيرفر بيعمل بالظبط.
  return double.parse((earthKm * c).toStringAsFixed(2));
}

double _rad(double deg) => deg * math.pi / 180;

/// شرائح التوصيل حسب المسافة، ونفس الأرقام موجودة في دالة place_order
/// على السيرفر، والسيرفر هو اللي بيحسب الفاتورة النهائية.
num deliveryFeeForDistance(double km) {
  if (km < 2) return 20;
  if (km < 5) return 25;
  if (km <= 10) return 35;
  return 45;
}

/// السعر القياسي للمنصة لكل فئة مسافة (نفس أرقام place_order).
num standardFeeForDistance(double km) => deliveryFeeForDistance(km);

/// وصف مختصر للمسافة بالعربي.
String distanceLabel(double km) {
  final value = km < 10 ? km.toStringAsFixed(1) : km.toStringAsFixed(0);
  return '$value كم';
}
