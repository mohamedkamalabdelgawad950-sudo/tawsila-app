import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/cart.dart';
import 'package:tawsila/models/menu_item.dart';
import 'package:tawsila/models/order_item.dart';
import 'package:tawsila/reorder.dart';

MenuItem _burger() => const MenuItem(
      id: 'item-1',
      name: 'برجر تجريبي',
      price: 55,
      variants: [
        MenuOption(id: 'v1', name: 'كبير', price: 70),
        MenuOption(id: 'v2', name: 'صغير', price: 45),
      ],
      addons: [
        MenuOption(id: 'a1', name: 'جبنة إضافية', price: 5),
        MenuOption(id: 'a2', name: 'بيكون', price: 10),
      ],
    );

void main() {
  setUp(() => Cart.instance.clear());

  group('أحجام وإضافات', () {
    test('نفس الصنف بحجمين مختلفين بيبقى سطرين', () {
      final cart = Cart.instance;
      cart.startStore('s', 'متجر', 10);
      cart.add('برجر تجريبي', 70, variant: 'كبير');
      cart.add('برجر تجريبي', 45, variant: 'صغير');
      expect(cart.lines.length, 2);
      expect(cart.count, 2);
      expect(cart.subtotal, 115);
    });

    test('نفس الحجم ونفس الإضافات بيتجمعوا في سطر واحد', () {
      final cart = Cart.instance;
      cart.startStore('s', 'متجر', 10);
      cart.add('برجر تجريبي', 80, variant: 'كبير', addons: ['جبنة إضافية']);
      cart.add('برجر تجريبي', 80, variant: 'كبير', addons: ['جبنة إضافية']);
      expect(cart.lines.length, 1);
      expect(cart.count, 2);
    });

    test('الإضافات المختلفة بتعمل سطر لوحدها', () {
      final cart = Cart.instance;
      cart.startStore('s', 'متجر', 10);
      cart.add('برجر تجريبي', 70, variant: 'كبير');
      cart.add('برجر تجريبي', 75, variant: 'كبير', addons: ['جبنة إضافية']);
      expect(cart.lines.length, 2);
    });

    test('الحفظ والاسترجاع بيفضلوا حافظين الحجم والإضافات', () {
      final cart = Cart.instance;
      cart.startStore('s', 'متجر', 10);
      cart.add('برجر تجريبي', 80, variant: 'كبير', addons: ['جبنة إضافية']);
      final json = cart.toJson();
      final line = (json['lines'] as List).first as Map;
      expect(line['variant'], 'كبير');
      expect(line['addons'], ['جبنة إضافية']);
    });

    test('سعر الوحدة بياخد الحجم والإضافات من المنيو', () {
      final item = _burger();
      expect(item.unitPrice(variant: 'كبير', addons: ['جبنة إضافية']), 75);
      expect(item.unitPrice(variant: 'صغير'), 45);
      expect(item.unitPrice(), 55);
    });

    test('إعادة الطلب بتحافظ على الحجم والإضافات', () {
      final plan = planReorder(
        orderItems: const [
          OrderItem(
            name: 'برجر تجريبي',
            price: 80,
            qty: 2,
            variant: 'كبير',
            addons: ['جبنة إضافية'],
          ),
        ],
        menu: [_burger()],
      );
      expect(plan.missing, isEmpty);
      expect(plan.lines.length, 1);
      expect(plan.lines.first.variant, 'كبير');
      expect(plan.lines.first.addons, ['جبنة إضافية']);
      expect(plan.lines.first.price, 75);
      expect(plan.lines.first.qty, 2);
    });

    test('إعادة الطلب بتقول لو الحجم بقى مش موجود', () {
      final plan = planReorder(
        orderItems: const [
          OrderItem(name: 'برجر تجريبي', qty: 1, variant: 'جامبو'),
        ],
        menu: [_burger()],
      );
      expect(plan.lines, isEmpty);
      expect(plan.missing.length, 1);
    });

    test('إضافات السيرفر (name و price) بتتقري في الطلب', () {
      final items = orderItemsFrom({
        'items': [
          {
            'name': 'برجر تجريبي',
            'price': 75,
            'qty': 1,
            'variant': 'كبير',
            'addons': [
              {'name': 'جبنة إضافية', 'price': 5},
            ],
          },
        ],
      });
      expect(items.first.variant, 'كبير');
      expect(items.first.addons, ['جبنة إضافية']);
      expect(items.first.optionsLabel, 'كبير + جبنة إضافية');
    });

    test('أصناف الطلبات القديمة اللي مفيهاش أحجام بتفضل زي ما هي', () {
      final items = orderItemsFrom({
        'items': [
          {'name': 'شاي', 'price': 10, 'qty': 1},
        ],
      });
      expect(items.length, 1);
      expect(items.first.variant, isNull);
      expect(items.first.addons, isEmpty);
      expect(items.first.optionsLabel, '');
    });
  });
}
