import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/home_highlights.dart';

Map<String, dynamic> order({
  required String id,
  required String storeId,
  required String storeName,
  String status = 'done',
  List<Map<String, dynamic>> items = const [],
  String createdAt = '2026-12-13T20:00:00+00:00',
}) =>
    {
      'id': id,
      'store_id': storeId,
      'store_name': storeName,
      'status': status,
      'created_at': createdAt,
      'items': items,
    };

void main() {
  group('آخر متجر', () {
    test('بياخد الأحدث', () {
      final store = lastOrderedStore([
        order(id: '1', storeId: 'pizza', storeName: 'بيتزا روميو'),
        order(id: '2', storeId: 'burger', storeName: 'برجر هاوس'),
      ]);
      expect(store!.id, 'pizza');
      expect(store.name, 'بيتزا روميو');
    });

    test('الطلب الملغي مش بيحسب', () {
      final store = lastOrderedStore([
        order(id: '1', storeId: 'pizza', storeName: 'بيتزا', status: 'cancelled'),
        order(id: '2', storeId: 'burger', storeName: 'برجر'),
      ]);
      expect(store!.id, 'burger');
    });

    test('مفيش طلبات = null', () {
      expect(lastOrderedStore(const []), isNull);
      expect(
          lastOrderedStore([
            order(id: '1', storeId: '', storeName: ''),
          ]),
          isNull);
    });
  });

  group('الأصناف الأكثر طلبًا', () {
    test('بيجمع الكميات ويرتب بالأكثر', () {
      final items = topOrderedItems([
        order(id: '1', storeId: 's', storeName: 'متجر', items: [
          {'name': 'برجر', 'qty': 2, 'price': 95},
          {'name': 'بطاطس', 'qty': 1, 'price': 25},
        ]),
        order(id: '2', storeId: 's', storeName: 'متجر', items: [
          {'name': 'برجر', 'qty': 1, 'price': 95},
          {'name': 'كولا', 'qty': 3, 'price': 10},
        ]),
      ]);
      expect(items.first.name, 'برجر');
      expect(items.first.count, 3);
      expect(items.map((i) => i.name).toList(), ['برجر', 'كولا', 'بطاطس']);
    });

    test('التساوي: الأحدث الأول', () {
      final items = topOrderedItems([
        order(id: '1', storeId: 's', storeName: 'متجر', items: [
          {'name': 'كولا', 'qty': 2},
        ]),
        order(id: '2', storeId: 's', storeName: 'متجر', items: [
          {'name': 'برجر', 'qty': 2},
        ]),
      ]);
      expect(items.map((i) => i.name).toList(), ['كولا', 'برجر']);
    });

    test('الطلبات الملغية مش بتتحسب', () {
      final items = topOrderedItems([
        order(id: '1', storeId: 's', storeName: 'متجر', status: 'cancelled', items: [
          {'name': 'برجر', 'qty': 9},
        ]),
        order(id: '2', storeId: 's', storeName: 'متجر', items: [
          {'name': 'كولا', 'qty': 1},
        ]),
      ]);
      expect(items.map((i) => i.name).toList(), ['كولا']);
    });

    test('الحد الأقصى والصفوف الغلط', () {
      final items = topOrderedItems([
        order(id: '1', storeId: 's', storeName: 'متجر', items: [
          {'name': 'a', 'qty': 5},
          {'name': 'b', 'qty': 4},
          {'name': '', 'qty': 3},
          {'name': 'c', 'qty': 0},
          {'nope': true},
        ]),
      ], limit: 2);
      expect(items.length, 2);
      expect(items.map((i) => i.name).toList(), ['a', 'b']);
    });

    test('آخر متجر للصنف من أحدث طلب، والسعر مش من الطلب القديم', () {
      final items = topOrderedItems([
        order(id: '1', storeId: 'burger', storeName: 'برجر هاوس', items: [
          {'name': 'برجر', 'qty': 1, 'price': 90},
        ]),
        order(id: '2', storeId: 'pizza', storeName: 'بيتزا', items: [
          {'name': 'برجر', 'qty': 1, 'price': 95},
        ]),
      ]);
      expect(items.first.storeId, 'burger');
      // السعر ما بيتعرضش غير من المنيو الحالي لنفس المتجر.
      expect(items.first.price, isNull);
    });

    test('مفيش أصناف = قائمة فاضية', () {
      expect(topOrderedItems(const []), isEmpty);
      expect(topOrderedItems([order(id: '1', storeId: 's', storeName: 'م')]),
          isEmpty);
    });
  });
}
