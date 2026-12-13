import 'models/menu_item.dart';

/// تنضيف النص العربي للمقارنة: بنوحّد أشكال الألف والياء والتاء المربوطة
/// ونشيل المسافات الزايدة، عشان البحث يلاقي «كشرى» و«كشري» و«أرز» و«ارز».
String normalizeArabic(String input) {
  return input
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');
}

/// فلترة أصناف منيو المتجر بالاسم أثناء الكتابة.
///
/// بترجّع فاضي لو الخانة فاضية، عشان الشاشة تعرض المنيو كامل في الحالة دي.
List<MenuItem> filterMenuByName(List<MenuItem> items, String query) {
  final needle = normalizeArabic(query);
  if (needle.isEmpty) return const [];
  return [
    for (final item in items)
      if (normalizeArabic(item.name).contains(needle)) item,
  ];
}
