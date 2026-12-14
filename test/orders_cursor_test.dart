import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/api.dart';

void main() {
  group('مؤشر الترقيم', () {
    test('وقت الطلب + المعرّف', () {
      expect(
        Api.ordersCursorOf({
          'id': 'abc',
          'created_at': '2026-12-13T20:00:00+00:00',
        }),
        '2026-12-13T20:00:00+00:00|abc',
      );
    });

    test('ناقص = مفيش مؤشر', () {
      expect(Api.ordersCursorOf(const {}), isNull);
      expect(Api.ordersCursorOf(const {'id': 'abc'}), isNull);
      expect(Api.ordersCursorOf(const {'created_at': 'x'}), isNull);
    });
  });

  group('استعلام الصفحة', () {
    test('أول صفحة: من غير شرط أقدم ومن غير offset', () {
      final q = Api.ordersPageQuery(limit: 20);
      expect(q['limit'], '21');
      expect(q['order'], 'created_at.desc,id.desc');
      expect(q.containsKey('or'), isFalse);
      expect(q.containsKey('offset'), isFalse);
      // حقل الوقت اللي عندهم زي ما هو.
      expect(q['select'], contains('created_at'));
      expect(q['select'], contains('taken_at'));
    });

    test('صفحة أقدم: شرط cursor', () {
      final q = Api.ordersPageQuery(
        limit: 20,
        before: '2026-12-13T20:00:00+00:00|abc',
      );
      expect(q.containsKey('offset'), isFalse);
      expect(q['or'],
          '(created_at.lt.2026-12-13T20:00:00+00:00,and(created_at.eq.2026-12-13T20:00:00+00:00,id.lt.abc))');
    });

    test('مؤشر غلط بيتجاهل', () {
      expect(Api.ordersPageQuery(before: 'مفيش-فاصل').containsKey('or'), isFalse);
    });
  });
}
