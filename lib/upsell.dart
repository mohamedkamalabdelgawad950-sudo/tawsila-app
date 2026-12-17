import 'models/menu_item.dart';

/// أقصى عدد اقتراحات بنعرضها في السلة. تلاتة كفاية: أكتر من كده بيبقى
/// إعلان مش اقتراح.
const int upsellLimit = 3;

/// أقل سعر بنقترحه. الأصناف ببلاش أو بسعر صفر مش حاجة تتضاف للسلة.
const double upsellMinPrice = 1;

/// بيختار من منيو نفس المتجر أصناف نقترحها على العميل وهو بيراجع سلته.
///
/// القواعد، وكلها عشان الاقتراح يبقى ضغطة واحدة ومش مفاجأة:
/// - من نفس المتجر بس، لأن السلة متجر واحد.
/// - متاح، ومش موجود في السلة أصلًا.
/// - من غير أحجام ولا إضافات: صنف ليه اختيارات محتاج نافذة اختيار،
///   والاقتراح السريع مش مكانها.
/// - الأرخص الأول، عشان الاقتراح يزوّد الطلب شوية مش يضاعفه.
List<MenuItem> pickUpsells(
  List<MenuItem> menu, {
  Set<String> cartIds = const <String>{},
  Set<String> cartNames = const <String>{},
  int limit = upsellLimit,
}) {
  if (limit <= 0) return const <MenuItem>[];
  final picked = <MenuItem>[];
  for (final item in menu) {
    if (!item.available) continue;
    if (item.id.isEmpty) continue;
    if (item.price < upsellMinPrice) continue;
    if (item.hasOptions) continue;
    if (cartIds.contains(item.id)) continue;
    if (cartNames.contains(item.name.trim())) continue;
    picked.add(item);
  }
  picked.sort((a, b) {
    final byPrice = a.price.compareTo(b.price);
    if (byPrice != 0) return byPrice;
    return a.name.compareTo(b.name);
  });
  return picked.length <= limit ? picked : picked.sublist(0, limit);
}
