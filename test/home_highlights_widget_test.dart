import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/api.dart';
import 'package:tawsila/models/home_highlights.dart';

Map<String, dynamic> order({
  required String id,
  required String storeId,
  required String storeName,
}) =>
    {
      'id': id,
      'store_id': storeId,
      'store_name': storeName,
      'status': 'done',
      'created_at': '2026-12-13T20:00:00+00:00',
      'items': const [
        {'name': 'برجر', 'qty': 1},
      ],
    };

OrdersPage pageOf(List<Map<String, dynamic>> rows) =>
    OrdersPage(rows: rows, hasMore: false, nextCursor: null);

/// نفس اللي الرئيسية بتعمله: ListenableBuilder بيقرا الحالة وخلاص.
Widget host(HomeHighlights h) => Directionality(
      textDirection: TextDirection.rtl,
      child: ListenableBuilder(
        listenable: h,
        builder: (context, _) =>
            Text(h.hasAnything ? 'store:${h.lastStoreId}' : 'empty'),
      ),
    );

void main() {
  group('دورة حياة الواجهة', () {
    testWidgets('أول عرض بعد تسجيل الدخول: مفيش حالة قبل الدخول، وبعده بتظهر',
        (tester) async {
      String? account; // مسجّل خروج
      var calls = 0;
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async {
          calls++;
          return pageOf([
            order(id: '1', storeId: 'burger', storeName: 'برجر هاوس'),
          ]);
        },
        menu: (items) async => const {},
      );

      await tester.pumpWidget(host(h));
      await tester.pump();
      expect(find.text('empty'), findsOneWidget);
      expect(calls, 0, reason: 'من غير حساب مفيش أي نداء');

      // تسجيل الدخول: الإشارة بتيجي من دورة حياة المصادقة، مش من build.
      account = 'uuid-a';
      h.handleAccountChange('uuid-a');
      await tester.pumpAndSettle();

      expect(find.text('store:burger'), findsOneWidget);
      expect(calls, 1);
    });

    testWidgets('build مش بيغيّر حالة ومش بيبعت إشعار', (tester) async {
      String? account = 'uuid-a';
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) async => pageOf([
          order(id: '1', storeId: 'burger', storeName: 'برجر هاوس'),
        ]),
        menu: (items) async => const {},
      );
      await h.refresh();

      var notifications = 0;
      h.addListener(() => notifications++);

      await tester.pumpWidget(host(h));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // لو build نادى أي حاجة بتعمل notify، كان الاختبار وقع بـ
      // "setState() or markNeedsBuild() called during build".
      expect(notifications, 0);
      expect(find.text('store:burger'), findsOneWidget);
    });

    testWidgets('تبديل حساب والطلب لسه في الطريق: رد الحساب القديم بيترمى',
        (tester) async {
      String? account = 'uuid-a';
      final a = Completer<OrdersPage>();
      final b = Completer<OrdersPage>();
      final h = HomeHighlights.test(
        accountOf: () => account,
        orders: (limit) => account == 'uuid-a' ? a.future : b.future,
        menu: (items) async => const {},
      );

      await tester.pumpWidget(host(h));
      unawaited(h.refresh());
      await tester.pump();
      expect(find.text('empty'), findsOneWidget);

      // الحساب اتبدل والطلب الأول لسه ما رجعش.
      account = 'uuid-b';
      h.handleAccountChange('uuid-b');
      await tester.pump();
      expect(find.text('empty'), findsOneWidget);

      // رد الحساب القديم وصل: بيترمى.
      a.complete(pageOf([
        order(id: '1', storeId: 'burger-a', storeName: 'متجر أ'),
      ]));
      await tester.pumpAndSettle();
      expect(find.text('empty'), findsOneWidget);

      // رد الحساب الجديد وصل.
      b.complete(pageOf([
        order(id: '2', storeId: 'pizza-b', storeName: 'متجر ب'),
      ]));
      await tester.pumpAndSettle();
      expect(find.text('store:pizza-b'), findsOneWidget);
    });
  });
}
