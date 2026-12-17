import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/home_store.dart';

HomeStore _store({
  required String id,
  required String name,
  double? lat,
  double? lng,
  double fee = 10,
  int? maxMinutes,
  bool autoHours = false,
  String? openTime,
  String? closeTime,
}) =>
    HomeStore(
      id: id,
      name: name,
      category: 'مطاعم',
      emoji: '',
      rating: 0,
      deliveryFee: fee,
      icon: iconForCategory('مطاعم'),
      latitude: lat,
      longitude: lng,
      deliveryMaxMinutes: maxMinutes,
      autoHours: autoHours,
      openTime: openTime,
      closeTime: closeTime,
    );

void main() {
  group('حساب المسافة', () {
    test('نفس النقطة = صفر', () {
      expect(haversineKm(30.0, 31.0, 30.0, 31.0), closeTo(0, 0.001));
    });

    test('القاهرة للإسكندرية حوالي ١٨٠ كم', () {
      final km = haversineKm(30.0444, 31.2357, 31.2001, 29.9187);
      expect(km, greaterThan(170));
      expect(km, lessThan(190));
    });

    test('المسافة القصيرة بتطلع بالمتر', () {
      // حوالي ١.١ كم شمال نقطة البداية.
      final km = haversineKm(30.0, 31.0, 30.01, 31.0);
      expect(km, closeTo(1.11, 0.05));
    });

    test('نص المسافة بيتقري صح للعميل', () {
      expect(distanceLabel(0.35), '350 م');
      expect(distanceLabel(0.999), '999 م');
      expect(distanceLabel(1.24), '1.2 كم');
      expect(distanceLabel(12.0), '12.0 كم');
    });
  });

  group('ترتيب الأقرب', () {
    // العميل في المعادي تقريبًا.
    const myLat = 29.96;
    const myLng = 31.25;
    final stores = [
      _store(id: 'far', name: 'بعيد', lat: 30.10, lng: 31.40, maxMinutes: 10),
      _store(id: 'near', name: 'قريب', lat: 29.97, lng: 31.26, maxMinutes: 40),
      _store(id: 'nogeo', name: 'بدون مكان'),
    ];

    test('الأقرب الأول واللي ملوش مكان في الآخر', () {
      final out = filterStores(stores,
          nearest: true, nearLat: myLat, nearLng: myLng, minutesOfDay: 720);
      expect(out.map((s) => s.id), ['near', 'far', 'nogeo']);
      expect(out.first.distanceKm, isNotNull);
      expect(out.first.distanceKm!, lessThan(out[1].distanceKm!));
      expect(out.last.distanceKm, isNull);
    });

    test('المسافة بتتحسب من مكان المتجر نفسه', () {
      final out = filterStores(stores,
          nearest: true, nearLat: myLat, nearLng: myLng, minutesOfDay: 720);
      final near = out.firstWhere((s) => s.id == 'near');
      expect(near.distanceKm, closeTo(1.4, 0.5));
    });

    test('الأقرب بيغلب الأسرع', () {
      final out = filterStores(stores,
          nearest: true,
          fastest: true,
          nearLat: myLat,
          nearLng: myLng,
          minutesOfDay: 720);
      expect(out.map((s) => s.id), ['near', 'far', 'nogeo']);
    });

    test('من غير إحداثيات الترتيب بيفضل زي ما هو', () {
      final out = filterStores(stores, nearest: true, minutesOfDay: 720);
      expect(out.map((s) => s.id), ['far', 'near', 'nogeo']);
    });

    test('الأقرب مع فلتر مفتوح دلوقتي', () {
      final withHours = [
        _store(
            id: 'closed',
            name: 'مقفول',
            lat: 29.961,
            lng: 31.251,
            autoHours: true,
            openTime: '10:00:00',
            closeTime: '11:00:00'),
        ...stores,
      ];
      final out = filterStores(withHours,
          nearest: true,
          openNowOnly: true,
          nearLat: myLat,
          nearLng: myLng,
          minutesOfDay: 720);
      expect(out.map((s) => s.id), ['near', 'far', 'nogeo']);
    });
  });
}
