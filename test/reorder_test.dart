import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/menu_item.dart';
import 'package:tawsila/models/order_item.dart';
import 'package:tawsila/reorder.dart';

void main() {
  const orderItems = [
    OrderItem(name: 'طبق كشري كبير', price: 55, qty: 2),
    OrderItem(name: 'سلطة خضراء', price: 15, qty: 1),
    OrderItem(name: 'صنف اتشال من المنيو', price: 30, qty: 1),
  ];

  const menu = [
    MenuItem(id: 'a', name: 'طبق كشري كبير', price: 60),
    MenuItem(id: 'b', name: 'سلطة خضراء', price: 15),
    MenuItem(id: 'c', name: 'أرز بلبن', price: 25, available: false),
  ];

  group('إعادة الطلب', () {
    test('بيرجع الأصناف اللي لسه في المنيو بسعرها الحالي', () {
      final plan = planReorder(orderItems: orderItems, menu: menu);
      expect(plan.lines, hasLength(2));
      expect(plan.lines.first.name, 'طبق كشري كبير');
      expect(plan.lines.first.price, 60); // سعر المنيو الحالي مش القديم
      expect(plan.lines.first.qty, 2);
      expect(plan.count, 3);
      expect(plan.subtotal, 135);
    });

    test('بيقول الأصناف اللي بقت مش متاحة', () {
      final plan = planReorder(orderItems: orderItems, menu: menu);
      expect(plan.missing, ['صنف اتشال من المنيو']);
    });

    test('الصنف اللي خلص بيتعامل كأنه مش موجود', () {
      const only = [OrderItem(name: 'أرز بلبن', price: 25)];
      final plan = planReorder(orderItems: only, menu: menu);
      expect(plan.isEmpty, isTrue);
      expect(plan.missing, ['أرز بلبن']);
    });

    test('لو كل الأصناف مش متاحة الخطة بتطلع فاضية', () {
      const only = [OrderItem(name: 'صنف قديم', price: 10)];
      final plan = planReorder(orderItems: only, menu: menu);
      expect(plan.isEmpty, isTrue);
      expect(plan.count, 0);
      expect(plan.subtotal, 0);
    });
  });

  group('أصناف الطلب', () {
    test('بتتقرأ من صف orders وبنتجاهل الصفوف الغلط', () {
      final items = orderItemsFrom({
        'items': [
          {'name': 'طبق كشري كبير', 'price': 55, 'qty': 2},
          {'name': '', 'price': 5, 'qty': 1},
          {'name': 'سلطة خضراء', 'price': 15, 'qty': 0},
        ],
      });
      expect(items, hasLength(1));
      expect(items.single.name, 'طبق كشري كبير');
      expect(items.single.qty, 2);
    });

    test('صف مفيهوش أصناف بيرجع فاضي', () {
      expect(orderItemsFrom({'items': null}), isEmpty);
      expect(orderItemsFrom({}), isEmpty);
    });
  });
}
