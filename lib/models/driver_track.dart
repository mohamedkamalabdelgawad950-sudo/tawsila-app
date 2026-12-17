import 'home_store.dart' show haversineKm, distanceLabel;

/// آخر مكان معروف للمندوب على الطلب، زي ما هو على صف `orders`.
///
/// بنخزّن آخر نقطة بس، فالتتبع ده «هو فين دلوقتي» مش تاريخ مسار.
class DriverTrack {
  final double lat;
  final double lng;
  final DateTime? seenAt;

  /// المسافة من عنوان العميل، لو الطلب فيه إحداثيات للعنوان.
  final double? distanceKm;

  const DriverTrack({
    required this.lat,
    required this.lng,
    this.seenAt,
    this.distanceKm,
  });

  /// بعد كده بنقول للعميل إن ده آخر مكان معروف، مش مكانه دلوقتي.
  static const Duration staleAfter = Duration(minutes: 5);

  bool isFreshAt(DateTime now) {
    final seen = seenAt;
    if (seen == null) return false;
    return now.difference(seen) < staleAfter;
  }

  /// «دلوقتي» أو «قبل ٣ دقايق» أو «قبل ساعة».
  String ageLabel(DateTime now) {
    final seen = seenAt;
    if (seen == null) return '';
    final diff = now.difference(seen);
    if (diff.inSeconds < 60) return 'دلوقتي';
    if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'قبل ${diff.inHours} ساعة';
    return 'قبل ${diff.inDays} يوم';
  }

  String? get distanceLabelText =>
      distanceKm == null ? null : distanceLabel(distanceKm!);

  /// بيقرا مكان المندوب من صف الطلب. بيرجّع null لو مفيش مكان أو الطلب
  /// مش في مرحلة التتبع.
  static DriverTrack? fromOrder(Map<String, dynamic> order, {DateTime? now}) {
    final status = '${order['status'] ?? ''}';
    if (status != 'way' && status != 'prep') return null;
    final lat = _num(order['driver_lat']);
    final lng = _num(order['driver_lng']);
    if (lat == null || lng == null) return null;
    final seen = DateTime.tryParse('${order['driver_seen_at'] ?? ''}');

    final cLat = _num(order['customer_lat']);
    final cLng = _num(order['customer_lng']);
    final distance =
        (cLat == null || cLng == null) ? null : haversineKm(lat, lng, cLat, cLng);

    return DriverTrack(
      lat: lat,
      lng: lng,
      seenAt: seen?.toLocal(),
      distanceKm: distance,
    );
  }

  static double? _num(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}
