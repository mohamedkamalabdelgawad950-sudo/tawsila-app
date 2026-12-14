import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/api.dart';
import 'package:tawsila/models/home_highlights.dart';

Map<String, dynamic> order({
  required String id,
  required String storeId,
  required String storeName,
  List<Map<String, dynamic>> items = const [],
}) =>
    {
      'id': id,
      'store_id': storeId,
      'store_name': storeName,
      'status': 'done',
      'created_at': '2026-12-13T20:00:00+00:00',
      'items': items,
    };

OrdersPage pageOf(List<Map<String, dynamic>> rows) =>
    OrdersPage(rows: rows, hasMore: false, nextCursor: null);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('الحالة مربوطة بالحساب', () {
    test('حساب أ: البيانات بتظهر', () async {
      String? account = 'uuid-a';
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async => pageOf([
          order(id: '1', storeId: 'burger', storeName: 'برجر هاوس', items: [
            {'name': 'برجر', 'qty': 2},
          ]),
        ]),
        menu: (items) async => const {},
      );
      await h.refresh();
      expect(h.hasAnything, isTrue);
      expect(h.lastStoreId, 'burger');
      expect(h.topItems.first.name, 'برجر');
    });

    test('تبديل الحساب: القسم بيختفي فورًا', () async {
      String? account = 'uuid-a';
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async => pageOf([
          order(id: '1', storeId: 'burger', storeName: 'برجر هاوس'),
        ]),
        menu: (items) async => const {},
      );
      await h.refresh();
      expect(h.lastStoreId, 'burger');

      // نفس الجهاز، حساب تاني: الإشارة بتيجي من دورة حياة المصادقة.
      account = 'uuid-b';
      h.handleAccountChange('uuid-b');
      expect(h.hasAnything, isFalse);
      expect(h.lastStoreId, isNull);
      expect(h.topItems, isEmpty);
    });

    test('تسجيل خروج: القسم بيختفي', () async {
      String? account = 'uuid-a';
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async => pageOf([
          order(id: '1', storeId: 'pizza', storeName: 'بيتزا'),
        ]),
        menu: (items) async => const {},
      );
      await h.refresh();
      expect(h.hasAnything, isTrue);

      account = null;
      h.handleAccountChange(null);
      expect(h.hasAnything, isFalse);
      expect(h.lastStoreId, isNull);
    });

    test('رد متأخر لحساب قديم بيتجاهل', () async {
      String? account = 'uuid-a';
      final completer = Completer<OrdersPage>();
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) => completer.future,
        menu: (items) async => const {},
      );

      final pending = h.refresh();
      // العميل سجل خروج قبل ما الرد يوصل.
      account = null;
      h.handleAccountChange(null);
      completer.complete(pageOf([
        order(id: '1', storeId: 'burger', storeName: 'برجر هاوس'),
      ]));
      await pending;

      expect(h.hasAnything, isFalse);
      expect(h.lastStoreId, isNull);
    });

    test('رد قديم بعد رد أحدث: الأحدث بس هو اللي بيتعرض', () async {
      String? account = 'uuid-a';
      final first = Completer<OrdersPage>();
      final second = Completer<OrdersPage>();
      var calls = 0;
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) {
          calls++;
          return calls == 1 ? first.future : second.future;
        },
        menu: (items) async => const {},
      );

      final p1 = h.refresh();
      final p2 = h.refresh(force: true);

      second.complete(pageOf([
        order(id: '2', storeId: 'koshary', storeName: 'كشري'),
      ]));
      await p2;
      expect(h.lastStoreId, 'koshary');

      first.complete(pageOf([
        order(id: '1', storeId: 'burger', storeName: 'برجر هاوس'),
      ]));
      await p1;
      expect(h.lastStoreId, 'koshary'); // الرد القديم اتجاهل
    });

    test('مفيش حساب مربوط: مفيش نداء ومفيش عرض', () async {
      String? account;
      var calls = 0;
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async {
          calls++;
          return pageOf(const []);
        },
        menu: (items) async => const {},
      );
      await h.refresh();
      expect(calls, 0);
      expect(h.hasAnything, isFalse);
    });

    test('تسجيل الدخول بعد ما كان مسجّل خروج: الحالة بتتربط قبل الطلب', () async {
      String? account;
      final completer = Completer<OrdersPage>();
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) => completer.future,
        menu: (items) async => const {},
      );

      await h.refresh(); // مسجّل خروج: مفيش نداء
      account = 'uuid-a';
      h.handleAccountChange('uuid-a');

      // الطلب لسه في الطريق، والحالة مربوطة بالحساب الجديد ومفيهاش بيانات.
      expect(h.hasAnything, isFalse);
      expect(h.lastStoreId, isNull);

      completer.complete(pageOf([
        order(id: '1', storeId: 'burger', storeName: 'برجر هاوس'),
      ]));
      await Future<void>.delayed(Duration.zero);
      expect(h.lastStoreId, 'burger');
    });
  });

  group('ربط المنيو بالمتجر + الصنف', () {
    test('نفس اسم الصنف في متجر تاني ما بياخدش سعره', () async {
      String? account = 'uuid-a';
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async => pageOf([
          order(id: '1', storeId: 'burger', storeName: 'برجر هاوس', items: [
            {'name': 'برجر', 'qty': 3},
          ]),
        ]),
        menu: (items) async => {
          // المنيو رجّع نفس الاسم من متجر تاني بس.
          'pizza|برجر': {'name': 'برجر', 'price': 120, 'store_id': 'pizza'},
        },
      );
      await h.refresh();
      expect(h.topItems.first.storeId, 'burger');
      // مفيش سعر مؤكد لنفس المتجر، فالسعر بيتخفي.
      expect(h.topItems.first.price, isNull);
    });

    test('نفس المتجر: السعر الحالي بيظهر', () async {
      String? account = 'uuid-a';
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async => pageOf([
          order(id: '1', storeId: 'burger', storeName: 'برجر هاوس', items: [
            {'name': 'برجر', 'qty': 1, 'price': 90},
          ]),
        ]),
        menu: (items) async => {
          'burger|برجر': {
            'name': 'برجر',
            'price': 95,
            'store_id': 'burger',
            'image_url': 'https://x/y.png',
          },
        },
      );
      await h.refresh();
      expect(h.topItems.first.price, 95);
      expect(h.topItems.first.imageUrl, 'https://x/y.png');
    });
  });
}
