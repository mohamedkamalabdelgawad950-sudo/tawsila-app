import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/schedule.dart';

DateTime _at(int day, int hour, int minute) =>
    DateTime(2026, 12, 20 + day, hour, minute);

void main() {
  group('شرائح وقت التوصيل', () {
    test('من غير وقت تحضير: بنستخدم الافتراضي ٤٥ دقيقة', () {
      expect(defaultPrepMinutes, 45);
      final slots = deliverySlots(
        now: _at(0, 10, 0),
        deliveryMinMinutes: null,
        openTime: '09:00:00',
        closeTime: '23:00:00',
      );
      expect(slots, isNotEmpty);
      // 10:00 + 45 = 10:45، مرفوعة لأقرب ربع ساعة = 10:45
      expect(slots.first, _at(0, 10, 45));
    });

    test('الافتراضي مش بيشتغل من غير مواعيد المتجر', () {
      final slots = deliverySlots(
        now: _at(0, 10, 0),
        deliveryMinMinutes: null,
        openTime: null,
        closeTime: null,
      );
      expect(slots, isEmpty);
    });

    test('من غير مواعيد متجر: مفيش شرائح (مفيش اختراع مواعيد)', () {
      final slots = deliverySlots(
        now: _at(0, 10, 0),
        deliveryMinMinutes: 45,
        openTime: null,
        closeTime: null,
      );
      expect(slots, isEmpty);
    });

    test('أول شريحة = دلوقتي + وقت التحضير مرفوع لأقرب ربع ساعة', () {
      final slots = deliverySlots(
        now: _at(0, 10, 7),
        deliveryMinMinutes: 45,
        openTime: '09:00:00',
        closeTime: '23:00:00',
      );
      // 10:07 + 45 = 10:52 -> 11:00
      expect(slots.first, _at(0, 11, 0));
      expect(slots.first.minute % 15, 0);
    });

    test('الشرائح بتبقى على ربع ساعة وبترتيب', () {
      final slots = deliverySlots(
        now: _at(0, 10, 0),
        deliveryMinMinutes: 30,
        openTime: '09:00:00',
        closeTime: '12:00:00',
      );
      for (final s in slots) {
        expect(s.minute % 15, 0);
      }
      for (var i = 1; i < slots.length; i++) {
        expect(slots[i].isAfter(slots[i - 1]), isTrue);
      }
      final today = slots
          .where((s) => s.day == _at(0, 12, 0).day)
          .toList();
      expect(today.last.isBefore(_at(0, 12, 0)), isTrue);
      expect(today.first, _at(0, 10, 30));
    });

    test('مفيش شرائح برّه مواعيد المتجر', () {
      final slots = deliverySlots(
        now: _at(0, 8, 0),
        deliveryMinMinutes: 15,
        openTime: '09:00:00',
        closeTime: '17:00:00',
      );
      expect(slots.first.isBefore(_at(0, 9, 0)), isFalse);
      expect(slots.where((s) => s.hour >= 17), isEmpty);
    });

    test('مش بيعدّي يومين قدام', () {
      final now = _at(0, 10, 0);
      final slots = deliverySlots(
        now: now,
        deliveryMinMinutes: 30,
        openTime: '00:00:00',
        closeTime: '00:00:00', // ٢٤ ساعة
      );
      expect(slots.last.isAfter(now.add(const Duration(days: 2))), isFalse);
      expect(slots.length, greaterThan(100));
    });

    test('مواعيد الليل اللي بتعدي نص الليل بتتحسب', () {
      // المتجر من 10 بالليل لـ 2 بعد نص الليل.
      final slots = deliverySlots(
        now: _at(0, 21, 0),
        deliveryMinMinutes: 30,
        openTime: '22:00:00',
        closeTime: '02:00:00',
      );
      expect(slots, isNotEmpty);
      final hours = slots.map((s) => s.hour).toSet();
      expect(hours.contains(23), isTrue);
      expect(hours.contains(1), isTrue);
      // مفيش شرائح في النهار.
      expect(slots.where((s) => s.hour > 2 && s.hour < 22), isEmpty);
    });

    test('المتجر المقفول دلوقتي بيدّي شرائح من أول ما يفتح', () {
      final slots = deliverySlots(
        now: _at(0, 6, 0),
        deliveryMinMinutes: 20,
        openTime: '09:00:00',
        closeTime: '23:00:00',
      );
      expect(slots.first, _at(0, 9, 0));
    });
  });

  group('تجميع الشرائح وعرضها', () {
    test('بيتجمّعوا باليوم وبالترتيب', () {
      final days = groupSlotsByDay([
        _at(0, 22, 0),
        _at(0, 22, 15),
        _at(1, 10, 0),
      ]);
      expect(days.length, 2);
      expect(days.first.slots.length, 2);
      expect(days.last.slots.single, _at(1, 10, 0));
    });

    test('قائمة فاضية = مفيش أيام', () {
      expect(groupSlotsByDay(const []), isEmpty);
    });

    test('اسم اليوم: النهارده وبكرة وبعده اسم اليوم', () {
      final now = _at(0, 10, 0);
      expect(slotDayLabel(_at(0, 20, 0), now), 'النهارده');
      expect(slotDayLabel(_at(1, 9, 0), now), 'بكرة');
      expect(slotDayLabel(_at(2, 9, 0), now), slotWeekdayName(_at(2, 9, 0).weekday));
    });

    test('الوقت بيتعرض ١٢ ساعة بص/م', () {
      expect(slotTimeLabel(_at(0, 7, 30)), '7:30 ص');
      expect(slotTimeLabel(_at(0, 19, 30)), '7:30 م');
      expect(slotTimeLabel(_at(0, 0, 5)), '12:05 ص');
      expect(slotTimeLabel(_at(0, 12, 0)), '12:00 م');
    });

    test('النص الكامل للوقت المطلوب', () {
      final now = _at(0, 10, 0);
      expect(requestedForLabel(_at(0, 19, 30), now: now), 'النهارده 7:30 م');
      expect(requestedForLabel(_at(1, 14, 0), now: now), 'بكرة 2:00 م');
    });
  });
}
