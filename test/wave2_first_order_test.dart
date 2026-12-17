import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/first_order.dart';

FirstOrderOffer _offer({
  bool eligible = true,
  bool pricingReady = true,
  String label = 'خصم 15% على أول طلب · لطلبات من 60 ج.م',
  double percent = 15,
  double minSubtotal = 60,
  double maxDiscount = 25,
}) =>
    FirstOrderOffer(
      eligible: eligible,
      pricingReady: pricingReady,
      label: label,
      percent: percent,
      minSubtotal: minSubtotal,
      maxDiscount: maxDiscount,
    );

void main() {
  group('عرض أول طلب — القراءة من السيرفر', () {
    test('بيقرا الحقول اللي first_order_offer بترجعها', () {
      final offer = FirstOrderOffer.fromJson(const {
        'eligible': true,
        'pricing_ready': true,
        'label': 'خصم 15% على أول طلب · لطلبات من 60 ج.م',
        'kind': 'percent',
        'value': 15,
        'min_subtotal': 60,
        'max_discount': 25,
      });
      expect(offer.eligible, isTrue);
      expect(offer.pricingReady, isTrue);
      expect(offer.percent, 15);
      expect(offer.minSubtotal, 60);
      expect(offer.maxDiscount, 25);
      expect(offer.label, contains('15%'));
    });

    test('أرقام جاية كنص بتتقري برضه', () {
      final offer = FirstOrderOffer.fromJson(const {
        'eligible': true,
        'pricing_ready': true,
        'label': 'عرض',
        'value': '15',
        'min_subtotal': '60',
        'max_discount': '25',
      });
      expect(offer.percent, 15);
      expect(offer.minSubtotal, 60);
      expect(offer.maxDiscount, 25);
    });

    test('رد فاضي أو مش مفهوم = مفيش عرض', () {
      final offer = FirstOrderOffer.fromJson(const {});
      expect(offer.eligible, isFalse);
      expect(offer.pricingReady, isFalse);
      expect(offer.label, isEmpty);
      expect(FirstOrderOffer.none.eligible, isFalse);
    });
  });

  group('عرض أول طلب — امتى يظهر', () {
    test('مستحق وفوق الحد ومفيش كوبون: يظهر', () {
      expect(_offer().showsFor(subtotal: 75), isTrue);
    });

    test('مش مستحق: مفيش حاجة تظهر', () {
      expect(_offer(eligible: false).showsFor(subtotal: 200), isFalse);
    });

    test('العرض مش متظبط في الإعدادات: مفيش حاجة تظهر', () {
      expect(_offer(pricingReady: false).showsFor(subtotal: 200), isFalse);
    });

    test('فيه كوبون متطبق: مفيش تراكم، فمفيش عرض', () {
      expect(_offer().showsFor(subtotal: 200, couponApplied: true), isFalse);
    });

    test('السلة أقل من الحد الأدنى: مفيش عرض', () {
      expect(_offer().showsFor(subtotal: 59.99), isFalse);
      expect(_offer().showsFor(subtotal: 60), isTrue);
    });

    test('السيرفر مبعتش نص: مفيش عرض حتى لو مستحق', () {
      expect(_offer(label: '   ').showsFor(subtotal: 200), isFalse);
    });
  });
}
