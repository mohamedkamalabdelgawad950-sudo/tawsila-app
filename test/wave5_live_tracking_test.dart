import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/driver_track.dart';

void main() {
  final now = DateTime(2026, 12, 17, 8, 0);

  Map<String, dynamic> order({
    String status = 'way',
    double? lat = 30.05,
    double? lng = 31.25,
    String? seen,
    double? cLat = 30.06,
    double? cLng = 31.25,
  }) =>
      {
        'status': status,
        'driver_lat': lat,
        'driver_lng': lng,
        'driver_seen_at': seen,
        'customer_lat': cLat,
        'customer_lng': cLng,
      };

  test('مكان المندوب بيتقرا والمسافة بتتحسب', () {
    final t = DriverTrack.fromOrder(
        order(seen: '2026-12-17T07:59:00Z', cLat: 30.06, cLng: 31.25),
        now: now)!;
    expect(t.lat, 30.05);
    expect(t.distanceKm, isNotNull);
    // ٠.٠١ درجة عرض ≈ ١.١ كم
    expect(t.distanceKm!, closeTo(1.11, 0.2));
    expect(t.distanceLabelText, contains('كم'));
  });

  test('من غير مكان أو بره مرحلة التتبع مفيش كارت', () {
    expect(DriverTrack.fromOrder(order(lat: null)), isNull);
    expect(DriverTrack.fromOrder(order(status: 'done')), isNull);
    expect(DriverTrack.fromOrder(order(status: 'cancelled')), isNull);
    expect(DriverTrack.fromOrder(order(status: 'new')), isNull);
  });

  test('مرحلة الاستلام كمان بتتعرض', () {
    expect(DriverTrack.fromOrder(order(status: 'prep')), isNotNull);
  });

  test('الحداثة: أقل من ٥ دقايق لحظي، وبعدها لأ', () {
    final fresh = DriverTrack(
        lat: 30, lng: 31, seenAt: now.subtract(const Duration(minutes: 2)));
    final stale = DriverTrack(
        lat: 30, lng: 31, seenAt: now.subtract(const Duration(minutes: 9)));
    expect(fresh.isFreshAt(now), isTrue);
    expect(stale.isFreshAt(now), isFalse);
    expect(DriverTrack(lat: 30, lng: 31).isFreshAt(now), isFalse);
  });

  test('نص العمر بيتقري بالعربي', () {
    expect(
        DriverTrack(lat: 30, lng: 31, seenAt: now.subtract(const Duration(seconds: 20)))
            .ageLabel(now),
        'دلوقتي');
    expect(
        DriverTrack(lat: 30, lng: 31, seenAt: now.subtract(const Duration(minutes: 3)))
            .ageLabel(now),
        'قبل 3 دقيقة');
    expect(
        DriverTrack(lat: 30, lng: 31, seenAt: now.subtract(const Duration(hours: 2)))
            .ageLabel(now),
        'قبل 2 ساعة');
  });

  test('من غير إحداثيات للعنوان مفيش مسافة', () {
    final t = DriverTrack.fromOrder(order(cLat: null, cLng: null))!;
    expect(t.distanceKm, isNull);
    expect(t.distanceLabelText, isNull);
  });
}
