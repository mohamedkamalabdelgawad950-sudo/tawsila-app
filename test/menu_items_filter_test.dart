import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/api.dart';

/// مطابقة أسماء الأصناف: مساواة نص كاملة، ومتاجر معزولة عن بعضها.
void main() {
  List<dynamic> row(String storeId, String name, num price) => [
        {
          'store_id': storeId,
          'name': name,
          'price': price,
          'image_url': 'https://x/$storeId-$name.png',
        }
      ];

  group('علامات الترقيم في اسم الصنف', () {
    test('الاسم بيتطابق حرفيًا زي ما هو', () {
      final out = menuItemsFromRows(
        [
          ...row('burger', 'برجر (دبل)', 120),
          ...row('burger', 'شاي, ليمون', 15),
          ...row('burger', 'بيتزا "خاصة"', 200),
          ...row('burger', 'بطاطس*', 30),
        ],
        [
          (storeId: 'burger', name: 'برجر (دبل)'),
          (storeId: 'burger', name: 'شاي, ليمون'),
          (storeId: 'burger', name: 'بيتزا "خاصة"'),
          (storeId: 'burger', name: 'بطاطس*'),
        ],
      );
      expect(out.length, 4);
      expect(out['burger|برجر (دبل)']!['price'], 120);
      expect(out['burger|شاي, ليمون']!['price'], 15);
      expect(out['burger|بيتزا "خاصة"']!['price'], 200);
      expect(out['burger|بطاطس*']!['price'], 30);
    });

    test('اسم من غير الأقواس مش بيتطابق مع اللي فيه أقواس', () {
      final out = menuItemsFromRows(
        row('burger', 'برجر دبل', 110),
        [(storeId: 'burger', name: 'برجر (دبل)')],
      );
      expect(out, isEmpty);
    });

    test('النجمة مش نمط: بطاطس ما بتطابقش بطاطس*', () {
      final out = menuItemsFromRows(
        row('burger', 'بطاطس كبيرة', 40),
        [(storeId: 'burger', name: 'بطاطس*')],
      );
      expect(out, isEmpty);
    });

    test('مسافة زيادة في الاسم بتفرق', () {
      final out = menuItemsFromRows(
        row('burger', 'برجر  دبل', 110),
        [(storeId: 'burger', name: 'برجر دبل')],
      );
      expect(out, isEmpty);
    });
  });

  group('كل متجر معزول لوحده', () {
    test('نفس الاسم في متجرين: كل واحد بياخد سعره', () {
      final out = menuItemsFromRows(
        [
          ...row('burger', 'برجر', 95),
          ...row('pizza', 'برجر', 150),
        ],
        [
          (storeId: 'burger', name: 'برجر'),
          (storeId: 'pizza', name: 'برجر'),
        ],
      );
      expect(out['burger|برجر']!['price'], 95);
      expect(out['pizza|برجر']!['price'], 150);
    });

    test('طلب متجر واحد ما بيرجّعش صنف متجر تاني', () {
      final out = menuItemsFromRows(
        row('pizza', 'برجر', 150),
        [(storeId: 'burger', name: 'برجر')],
      );
      expect(out, isEmpty);
    });

    test('صفوف غلط أو ناقصة بتتجاهل', () {
      final out = menuItemsFromRows(
        [
          'نص مش صف',
          {'name': 'برجر'},
          {'store_id': 'burger'},
          ...row('burger', 'برجر', 95),
        ],
        [(storeId: 'burger', name: 'برجر')],
      );
      expect(out.length, 1);
      expect(out['burger|برجر']!['price'], 95);
    });

    test('قائمة فاضية: مفيش مطابقة', () {
      expect(menuItemsFromRows(row('burger', 'برجر', 95), const []), isEmpty);
    });
  });
  group('نداء لكل متجر لوحده', () {
    test('متجر فشل ما بيمنعش باقي المتاجر', () async {
      final calls = <String>[];
      final out = await menuItemsByStore(
        {
          'burger': [(storeId: 'burger', name: 'برجر')],
          'pizza': [(storeId: 'pizza', name: 'بيتزا')],
          'koshary': [(storeId: 'koshary', name: 'كشري')],
        },
        (storeId) async {
          calls.add(storeId);
          if (storeId == 'pizza') throw Exception('الشبكة وقعت');
          return [
            {'store_id': storeId, 'name': _nameOf(storeId), 'price': 10},
          ];
        },
      );
      expect(calls.toSet(), {'burger', 'pizza', 'koshary'}); // نداء لكل متجر
      expect(out.length, 2);
      expect(out.containsKey('burger|برجر'), isTrue);
      expect(out.containsKey('koshary|كشري'), isTrue);
      expect(out.containsKey('pizza|بيتزا'), isFalse); // المتجر الفاشل بس
    });

    test('كل متجر بياخد صفوفه هو بس', () async {
      final out = await menuItemsByStore(
        {
          'burger': [(storeId: 'burger', name: 'برجر')],
          'pizza': [(storeId: 'pizza', name: 'برجر')],
        },
        (storeId) async => [
          {'store_id': 'burger', 'name': 'برجر', 'price': 95},
          {'store_id': 'pizza', 'name': 'برجر', 'price': 150},
        ],
      );
      expect(out['burger|برجر']!['price'], 95);
      expect(out['pizza|برجر']!['price'], 150);
    });

    test('متجر رجّع صفوف غلط: بيتجاهل من غير ما يوقع', () async {
      final out = await menuItemsByStore(
        {'burger': [(storeId: 'burger', name: 'برجر')]},
        (storeId) async => ['مش صف'],
      );
      expect(out, isEmpty);
    });
  });
}

String _nameOf(String storeId) =>
    const {'burger': 'برجر', 'pizza': 'بيتزا', 'koshary': 'كشري'}[storeId]!;
