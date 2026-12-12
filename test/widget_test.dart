import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/api.dart';
import 'package:tawsila/models/cart.dart';
import 'package:tawsila/models/home_store.dart';

void main() {
  group('السلة', () {
    setUp(() => Cart.instance.clear());

    test('بتجمع الأصناف وبتحدد الإجمالي', () {
      final cart = Cart.instance;
      cart.startStore('burger', 'برجر هاوس', 15);
      cart.add('تشيز برجر دبل', 85);
      cart.add('بطاطس مقلية', 30, qty: 2);

      expect(cart.count, 3);
      expect(cart.subtotal, 145);
      expect(cart.total, 160);
    });

    test('زيادة وتقليل الكمية وشيل الصنف', () {
      final cart = Cart.instance;
      cart.startStore('burger', 'برجر هاوس', 15);
      cart.add('تشيز برجر دبل', 85);
      cart.setQty('تشيز برجر دبل', 3);
      expect(cart.count, 3);
      expect(cart.subtotal, 255);
      cart.setQty('تشيز برجر دبل', 0);
      expect(cart.isEmpty, isTrue);
    });

    test('السلة لمتجر واحد بس', () {
      final cart = Cart.instance;
      cart.startStore('burger', 'برجر هاوس', 15);
      expect(cart.isSameStore('burger'), isTrue);
      expect(cart.isSameStore('pizza'), isFalse);
      cart.clear();
      expect(cart.isSameStore('pizza'), isTrue);
    });
  });

  test('تنسيق السعر من غير أصفار زيادة', () {
    expect(money(60), '60');
    expect(money(42.5), '42.5');
    expect(money(12.25), '12.25');
  });

  test('تنضيف رقم الموبايل المصري', () {
    expect(normalizeEgyptPhone('01012345678'), '01012345678');
    expect(normalizeEgyptPhone('+20 101 234 5678'), '01012345678');
    expect(normalizeEgyptPhone('1012345678'), '01012345678');
    expect(normalizeEgyptPhone('0101234567'), isNull);
    expect(normalizeEgyptPhone(''), isNull);
  });

  test('المتجر بيتقرأ من صف الداتابيز', () {
    final store = HomeStore.fromRow({
      'id': 'burger',
      'name': 'برجر هاوس',
      'category': 'برجر',
      'emoji': '🍔',
      'rating': 0,
      'delivery_fee': 15,
      'delivery_min_minutes': null,
      'delivery_max_minutes': null,
    });
    expect(store.name, 'برجر هاوس');
    expect(store.deliveryFee, 15);
    expect(store.deliveryTime, '');
    expect(store.emoji, '🍔');
  });
}
