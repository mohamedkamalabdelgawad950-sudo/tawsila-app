import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/menu_item.dart';
import 'package:tawsila/search.dart';

void main() {
  const menu = [
    MenuItem(id: '1', name: 'طبق كشري كبير', price: 60),
    MenuItem(id: '2', name: 'كشري باللحمة', price: 95),
    MenuItem(id: '3', name: 'طاجن مسقعة', price: 40),
    MenuItem(id: '4', name: 'سلطة خضراء', price: 15),
    MenuItem(id: '5', name: 'أرز بلبن', price: 25),
  ];

  group('البحث في المنيو', () {
    test('بيلاقي الأصناف اللي اسمها فيه الكلمة', () {
      final results = filterMenuByName(menu, 'كشري');
      expect(results.map((e) => e.name),
          ['طبق كشري كبير', 'كشري باللحمة']);
    });

    test('بيتجاهل المسافات الزايدة', () {
      expect(filterMenuByName(menu, '  كشري  '), hasLength(2));
    });

    test('بيتجاهل فروق الألف والياء والتاء المربوطة', () {
      // «ارز» من غير همزة، و«كشرى» بألف مقصورة، و«سلطه» بتاء مربوطة.
      expect(filterMenuByName(menu, 'ارز').single.name, 'أرز بلبن');
      expect(filterMenuByName(menu, 'كشرى'), hasLength(2));
      expect(filterMenuByName(menu, 'سلطه').single.name, 'سلطة خضراء');
    });

    test('الخانة الفاضية بترجّع فاضي عشان المنيو يظهر كامل', () {
      expect(filterMenuByName(menu, ''), isEmpty);
      expect(filterMenuByName(menu, '   '), isEmpty);
    });

    test('مفيش نتائج بترجّع ليستة فاضية', () {
      expect(filterMenuByName(menu, 'بيتزا'), isEmpty);
    });

    test('البحث بيشتغل بالحروف اللاتيني لو الاسم فيه', () {
      const items = [MenuItem(name: 'Pepsi 1L', price: 20)];
      expect(filterMenuByName(items, 'pepsi'), hasLength(1));
    });
  });

  test('تنضيف النص العربي', () {
    expect(normalizeArabic('  أرز  '), 'ارز');
    expect(normalizeArabic('كشرى'), 'كشري');
    expect(normalizeArabic('سلطة'), 'سلطه');
  });
}
