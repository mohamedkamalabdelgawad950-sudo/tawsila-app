import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/main.dart';
import 'package:tawsila/screens/home_screen.dart';

void main() {
  testWidgets('يفتح التطبيق ويعرض الرئيسية وكل المتاجر التسعة',
      (WidgetTester tester) async {
    // كبّر مساحة العرض عشان كل الأقسام تتـbuild دفعة واحدة
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const TawsilaApp());
    await tester.pumpAndSettle();

    // الرئيسية ظهرت
    expect(find.byType(HomeScreen), findsOneWidget);

    // أسماء المتاجر التسعة موجودة
    const storeNames = <String>[
      'كشري التحرير',
      'برجر هاوس',
      'بيتزا روميو',
      'قهوة النيل',
      'حلويات العبد',
      'مشويات الشرق',
      'سوبر ماركت المدينة',
      'دجاج كريسبي',
      'عصائر فريش',
    ];

    for (final name in storeNames) {
      expect(
        find.text(name, skipOffstage: false),
        findsWidgets,
        reason: 'المتجر "$name" المفروض يظهر',
      );
    }
  });
}
