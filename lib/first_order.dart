/// عرض أول طلب زي ما دالة `first_order_offer()` على السيرفر بترجعه.
///
/// كل حاجة هنا للعرض بس. السيرفر هو اللي بيحسب الخصم والإجمالي في
/// `quote_order` و`place_order`، والتطبيق بيعرض أرقام السيرفر زي ما هي
/// عشان اللي العميل يشوفه يبقى هو اللي بيتحسب.
class FirstOrderOffer {
  /// العميل لسه مستحق للعرض؟ (مفيش طلبات خلصت، ومستخدمش العرض قبل كده)
  final bool eligible;

  /// فيه نسبة متظبطة في إعدادات السيرفر؟ لو false يبقى العرض مش جاهز.
  final bool pricingReady;

  /// النص الجاهز من السيرفر، زي «خصم 15% على أول طلب · لطلبات من 60 ج.م».
  final String label;

  final double percent;
  final double minSubtotal;
  final double maxDiscount;

  const FirstOrderOffer({
    this.eligible = false,
    this.pricingReady = false,
    this.label = '',
    this.percent = 0,
    this.minSubtotal = 0,
    this.maxDiscount = 0,
  });

  /// مفيش عرض. بنستخدمه كقيمة ابتدائية وكبديل لما الطلب يفشل.
  static const FirstOrderOffer none = FirstOrderOffer();

  factory FirstOrderOffer.fromJson(Map<String, dynamic> json) =>
      FirstOrderOffer(
        eligible: json['eligible'] == true,
        pricingReady: json['pricing_ready'] == true,
        label: '${json['label'] ?? ''}'.trim(),
        percent: _num(json['value']),
        minSubtotal: _num(json['min_subtotal']),
        maxDiscount: _num(json['max_discount']),
      );

  /// الأرقام بترجع من jsonb، وساعات بتوصل كنص. بنقبل الاتنين.
  static double _num(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? 0;
    return 0;
  }

  /// هل نعرض الكارت للعميل دلوقتي؟
  ///
  ///  * لازم يكون مستحق والعرض متظبط في الإعدادات،
  ///  * ومفيش كوبون متطبق: العرض مش بيتراكم مع كوبون، وده نفس اللي
  ///    `place_order` بيعمله،
  ///  * والسلة وصلت الحد الأدنى،
  ///  * وفيه نص من السيرفر نعرضه.
  ///
  /// لو أي شرط مش متحقق مبنعرضش أي حاجة خالص، مش كارت رمادي.
  bool showsFor({required double subtotal, bool couponApplied = false}) {
    if (!eligible || !pricingReady) return false;
    if (couponApplied) return false;
    if (label.trim().isEmpty) return false;
    if (subtotal < minSubtotal) return false;
    return true;
  }
}
