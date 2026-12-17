import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/menu_item.dart';
import 'package:tawsila/upsell.dart';

MenuItem _item(
  String name, {
  String id = '',
  double price = 20,
  bool available = true,
  List<MenuOption> variants = const [],
  List<MenuOption> addons = const [],
}) =>
    MenuItem(
      id: id.isEmpty ? 'id-$name' : id,
      name: name,
      price: price,
      available: available,
      variants: variants,
      addons: addons,
    );

void main() {
  group('اقتراحات السلة', () {
    test('بيرجع الأرخص الأول وبحد أقصى تلاتة', () {
      final menu = [
        _item('كبير', price: 90),
        _item('وسط', price: 50),
        _item('صغير', price: 20),
        _item('إضافي', price: 10),
      ];
      final picked = pickUpsells(menu);
      expect(picked.length, 3);
      expect([for (final i in picked) i.price], [10, 20, 50]);
    });

    test('بيشيل اللي في السلة بالمعرّف وبالاسم', () {
      final menu = [
        _item('كولا', id: 'a', price: 15),
        _item('شيبسي', id: 'b', price: 20),
        _item('مياه', id: 'c', price: 5),
      ];
      final picked = pickUpsells(menu,
          cartIds: {'a'}, cartNames: {'شيبسي'});
      expect([for (final i in picked) i.name], ['مياه']);
    });

    test('الصنف اللي خلص مش بيتقترح', () {
      final menu = [
        _item('كولا', price: 15, available: false),
        _item('مياه', price: 5),
      ];
      final picked = pickUpsells(menu);
      expect([for (final i in picked) i.name], ['مياه']);
    });

    test('صنف ليه أحجام أو إضافات مش بيتقترح', () {
      final menu = [
        _item('بيتزا', price: 80, variants: const [MenuOption(name: 'كبير')]),
        _item('ساندوتش', price: 40, addons: const [MenuOption(name: 'جبنة')]),
        _item('مياه', price: 5),
      ];
      final picked = pickUpsells(menu);
      expect([for (final i in picked) i.name], ['مياه']);
    });

    test('سعر صفر أو معرّف فاضي مش بيتقترح', () {
      final menu = [
        _item('ببلاش', price: 0),
        MenuItem(name: 'من غير معرّف', price: 10),
        _item('مياه', price: 5),
      ];
      final picked = pickUpsells(menu);
      expect([for (final i in picked) i.name], ['مياه']);
    });

    test('منيو فاضي أو كله في السلة = مفيش اقتراحات', () {
      expect(pickUpsells(const []), isEmpty);
      final menu = [_item('كولا', id: 'a')];
      expect(pickUpsells(menu, cartIds: {'a'}), isEmpty);
    });

    test('نفس السعر بيتفضل بالاسم عشان الترتيب يبقى ثابت', () {
      final menu = [_item('ب', price: 10), _item('أ', price: 10)];
      final picked = pickUpsells(menu);
      expect([for (final i in picked) i.name], ['أ', 'ب']);
    });

    test('حد أقصى مخصص بيتحترم', () {
      final menu = [
        for (var i = 0; i < 6; i++) _item('صنف$i', id: 'p$i', price: 10.0 + i),
      ];
      expect(pickUpsells(menu, limit: 1).length, 1);
      expect(pickUpsells(menu, limit: 0), isEmpty);
      expect(pickUpsells(menu, limit: 10).length, 6);
    });
  });
}
