import 'models/home_store.dart' show minutesOfDayOf, storeHoursOpen;

/// دقايق بين الشريحة والتانية.
const int scheduleGranularityMinutes = 15;

/// أقصى حد نقدر نجدول له: يومين قدام.
const int scheduleHorizonDays = 2;

/// وقت التحضير الافتراضي لما المتجر ما حددش `delivery_min_minutes`.
///
/// ده **افتراضي في التطبيق**، مش داتا من المتجر ومش مكتوب في الداتابيز:
/// المتجر اللي مالوش وقت محدد بنحسبله ٤٥ دقيقة عشان العميل يقدر يختار
/// وقت. لو الرقم ده اتغير، بيتغير من هنا وبس.
const int defaultPrepMinutes = 45;

/// يوم من أيام الجدولة، ومعاه شرائحه.
class SlotDay {
  final DateTime day;
  final List<DateTime> slots;

  const SlotDay({required this.day, required this.slots});
}

/// شرائح وقت التوصيل المتاحة لمتجر واحد.
///
/// كل حاجة هنا من الداتا اللي عندنا، مفيش اختراع:
/// - أول وقت ممكن = دلوقتي + `delivery_min_minutes`، ومرفوع لأقرب ربع ساعة.
///   لو المتجر مالوش وقت محدد، بنستخدم [defaultPrepMinutes] (افتراضي
///   في التطبيق، مش داتا المتجر).
/// - آخر وقت = دلوقتي + يومين.
/// - الشريحة لازم تكون جوه مواعيد المتجر، وبنفس قاعدة `store_in_hours`
///   اللي على السيرفر (نفس الدالة اللي الفلتر بيستخدمها).
/// - من غير مواعيد فتح: مفيش شرائح خالص، والشاشة بتعرض «دلوقتي» بس.
///   مفيش مواعيد افتراضية بنخترعها، الافتراضي الوحيد هو وقت التحضير.
List<DateTime> deliverySlots({
  required DateTime now,
  int? deliveryMinMinutes,
  String? openTime,
  String? closeTime,
  int granularityMinutes = scheduleGranularityMinutes,
  int horizonDays = scheduleHorizonDays,
}) {
  if (minutesOfDayOf(openTime) == null || minutesOfDayOf(closeTime) == null) {
    return const [];
  }
  // وقت التحضير: داتا المتجر لو موجودة، وإلا الافتراضي اللي فوق.
  final prep = (deliveryMinMinutes == null || deliveryMinMinutes < 0)
      ? defaultPrepMinutes
      : deliveryMinMinutes;
  final step = granularityMinutes <= 0
      ? scheduleGranularityMinutes
      : granularityMinutes;
  final earliest = now.add(Duration(minutes: prep));

  // بنرفع لأقرب ربع ساعة جاي، عشان الشرائح تبقى على :00 و :15 و :30 و :45.
  var first = DateTime(earliest.year, earliest.month, earliest.day,
      earliest.hour, earliest.minute);
  final rest = first.minute % step;
  if (rest != 0) first = first.add(Duration(minutes: step - rest));

  final horizon = now.add(Duration(days: horizonDays));
  final out = <DateTime>[];
  for (var t = first; !t.isAfter(horizon); t = t.add(Duration(minutes: step))) {
    if (!storeHoursOpen(openTime, closeTime, t.hour * 60 + t.minute)) continue;
    out.add(t);
  }
  return out;
}

/// بيجمّع الشرائح باليوم، وبيحافظ على ترتيبها. اليوم الفاضي مش بيظهر.
List<SlotDay> groupSlotsByDay(List<DateTime> slots) {
  final out = <SlotDay>[];
  for (final slot in slots) {
    final day = DateTime(slot.year, slot.month, slot.day);
    if (out.isNotEmpty && out.last.day == day) {
      out.last.slots.add(slot);
    } else {
      out.add(SlotDay(day: day, slots: [slot]));
    }
  }
  return out;
}

/// اسم اليوم اللي بيتعرض في الجدولة: النهارده، بكرة، أو اسم اليوم.
String slotDayLabel(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(day.year, day.month, day.day);
  final diff = target.difference(today).inDays;
  if (diff == 0) return 'النهارده';
  if (diff == 1) return 'بكرة';
  return slotWeekdayName(target.weekday);
}

/// أسماء الأيام بالعربي، الاثنين = ١ زي ما DateTime بيعد.
String slotWeekdayName(int weekday) {
  switch (weekday) {
    case DateTime.monday:
      return 'الاثنين';
    case DateTime.tuesday:
      return 'الثلاثاء';
    case DateTime.wednesday:
      return 'الأربعاء';
    case DateTime.thursday:
      return 'الخميس';
    case DateTime.friday:
      return 'الجمعة';
    case DateTime.saturday:
      return 'السبت';
    case DateTime.sunday:
      return 'الأحد';
    default:
      return '';
  }
}

/// الوقت اللي بيتعرض للعميل: «7:30 م». أرقام لاتينية زي باقي التطبيق.
String slotTimeLabel(DateTime at) {
  var hour = at.hour % 12;
  if (hour == 0) hour = 12;
  final minute = at.minute.toString().padLeft(2, '0');
  final suffix = at.hour < 12 ? 'ص' : 'م';
  return '$hour:$minute $suffix';
}

/// نص كامل للوقت المطلوب: «النهارده 7:30 م» أو «بكرة 2:00 م».
String requestedForLabel(DateTime at, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  return '${slotDayLabel(at, ref)} ${slotTimeLabel(at)}';
}
