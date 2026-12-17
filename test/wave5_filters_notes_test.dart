import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawsila/models/cart.dart';
import 'package:tawsila/models/home_store.dart';
import 'package:tawsila/models/order_item.dart';

HomeStore _store({
  required String id,
  required String name,
  String category = 'مطاعم',
  double fee = 10,
  int? minMinutes,
  int? maxMinutes,
  String? openTime,
  String? closeTime,
  bool autoHours = false,
}) =>
    HomeStore(
      id: id,
      name: name,
      category: category,
      emoji: '',
      rating: 0,
      deliveryFee: fee,
      icon: iconForCategory(category),
      deliveryMinMinutes: minMinutes,
      deliveryMaxMinutes: maxMinutes,
      openTime: openTime,
      closeTime: closeTime,
      autoHours: autoHours,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('مواعيد المتجر', () {
    test('مفيش مواعيد = مفتوح', () {
      expect(storeHoursOpen(null, null, 0), isTrue);
      expect(storeHoursOpen('09:00:00', null, 180), isTrue);
    });

    test('نفس وقت الفتح والقفل = مفتوح ٢٤ ساعة', () {
      expect(storeHoursOpen('09:00:00', '09:00:00', 3 * 60), isTrue);
    });

    test('فترة عادية: وقت القفل نفسه مش داخل الفترة', () {
      expect(storeHoursOpen('09:00:00', '23:00:00', 9 * 60), isTrue);
      expect(storeHoursOpen('09:00:00', '23:00:00', 22 * 60 + 59), isTrue);
      expect(storeHoursOpen('09:00:00', '23:00:00', 23 * 60), isFalse);
      expect(storeHoursOpen('09:00:00', '23:00:00', 8 * 60 + 59), isFalse);
    });

    test('فترة بتعدي نص الليل', () {
      expect(storeHoursOpen('22:00:00', '02:00:00', 23 * 60), isTrue);
      expect(storeHoursOpen('22:00:00', '02:00:00', 60), isTrue);
      expect(storeHoursOpen('22:00:00', '02:00:00', 2 * 60), isFalse);
      expect(storeHoursOpen('22:00:00', '02:00:00', 12 * 60), isFalse);
    });

    test('وقت غلط بيتعامل كأنه مش موجود', () {
      expect(minutesOfDayOf('abc'), isNull);
      expect(minutesOfDayOf('25:00'), isNull);
      expect(minutesOfDayOf('09:30:00'), 570);
    });

    test('auto_hours مقفول: المتجر مفتوح مهما كانت المواعيد', () {
      final s = _store(
          id: 'a',
          name: 'أ',
          openTime: '10:00:00',
          closeTime: '11:00:00');
      expect(s.isOpenAt(3 * 60), isTrue);
    });

    test('auto_hours شغال: المواعيد بتحكم', () {
      final s = _store(
          id: 'a',
          name: 'أ',
          openTime: '10:00:00',
          closeTime: '11:00:00',
          autoHours: true);
      expect(s.isOpenAt(10 * 60 + 30), isTrue);
      expect(s.isOpenAt(12 * 60), isFalse);
    });
  });

  group('فلاتر المتاجر', () {
    final stores = [
      _store(id: '1', name: 'ب', fee: 0, minMinutes: 20, maxMinutes: 35),
      _store(id: '2', name: 'أ', fee: 15, minMinutes: 10, maxMinutes: 20),
      _store(
          id: '3',
          name: 'ج',
          fee: 20,
          openTime: '10:00:00',
          closeTime: '11:00:00',
          autoHours: true),
    ];

    test('مفيش فلاتر = نفس الترتيب', () {
      final out = filterStores(stores, minutesOfDay: 12 * 60);
      expect(out.map((s) => s.id), ['1', '2', '3']);
    });

    test('توصيل مجاني', () {
      final out =
          filterStores(stores, freeDeliveryOnly: true, minutesOfDay: 12 * 60);
      expect(out.map((s) => s.id), ['1']);
    });

    test('مفتوح دلوقتي بيشيل اللي بره مواعيده', () {
      final out =
          filterStores(stores, openNowOnly: true, minutesOfDay: 12 * 60);
      expect(out.map((s) => s.id), ['1', '2']);
    });

    test('الأسرع: أقل وقت الأول واللي مالوش وقت في الآخر', () {
      final out = filterStores(stores, fastest: true, minutesOfDay: 12 * 60);
      expect(out.map((s) => s.id), ['2', '1', '3']);
    });

    test('فلترين مع بعض', () {
      final out = filterStores(stores,
          openNowOnly: true, fastest: true, minutesOfDay: 10 * 60 + 30);
      expect(out.map((s) => s.id), ['2', '1', '3']);
    });
  });

  group('ملاحظة الصنف', () {
    test('الملاحظة جزء من مفتاح السطر', () {
      final a = CartLine(id: 'x', name: 'كبدة', price: 50, note: 'من غير بصل');
      final b = CartLine(id: 'x', name: 'كبدة', price: 50, note: 'شطة زيادة');
      final c = CartLine(id: 'x', name: 'كبدة', price: 50);
      expect(a.key, isNot(b.key));
      expect(a.key, isNot(c.key));
    });

    test('الملاحظة بتتحفظ مع السطر وبتتبعت في الطلب', () {
      SharedPreferences.setMockInitialValues({});
      final cart = Cart.instance..clear();
      cart.startStore('s1', 'متجر', 10);
      cart.add('كبدة', 50, id: 'x', note: '  من غير بصل  ');
      expect(cart.lines.single.noteLabel, 'من غير بصل');
      expect(cart.lines.single.toJson()['note'], 'من غير بصل');
      cart.setNote(cart.lines.single.key, 'شطة زيادة');
      expect(cart.lines.single.noteLabel, 'شطة زيادة');
      cart.setNote(cart.lines.single.key, '   ');
      expect(cart.lines.single.noteLabel, isEmpty);
      expect(cart.lines.single.toJson().containsKey('note'), isFalse);
      cart.clear();
    });

    test('ملاحظة السلة بترجع بعد ما التطبيق يتقفل', () async {
      SharedPreferences.setMockInitialValues({});
      final cart = Cart.instance..clear();
      cart.startStore('s1', 'متجر', 10);
      cart.add('كبدة', 50, id: 'x', note: 'من غير بصل');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('td_cart');
      expect(saved, contains('من غير بصل'));
      cart.clear();
      // مسح السلة بيتحفظ في الخلفية، فبنستنى الحفظ ده يتم الأول.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      // بنرجّع نفس اللي اتخزن ونقراه، كأن التطبيق اتقفل وفتح.
      await prefs.setString('td_cart', saved!);
      await cart.restore();
      expect(cart.lines.single.noteLabel, 'من غير بصل');
      cart.clear();
    });

    test('الملاحظة بتتقرا من صف الطلب', () {
      final item = OrderItem.fromRow({
        'name': 'كبدة',
        'price': 50,
        'qty': 2,
        'note': '  من غير بصل ',
      });
      expect(item.noteLabel, 'من غير بصل');
      expect(OrderItem.fromRow({'name': 'كبدة', 'qty': 1}).noteLabel, isEmpty);
    });
  });
}
