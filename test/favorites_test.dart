import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawsila/models/favorites.dart';
import 'package:tawsila/models/home_store.dart';
import 'package:tawsila/models/menu_item.dart';
import 'package:tawsila/screens/favorites_screen.dart';

HomeStore _burger() => HomeStore.fromRow({
      'id': 'burger',
      'name': 'برجر هاوس',
      'category': 'برجر',
      'emoji': '🍔',
      'rating': 4.5,
      'delivery_fee': 15,
      'delivery_min_minutes': 20,
      'delivery_max_minutes': 35,
      'latitude': 30.5,
      'longitude': 31.0,
    });

const MenuItem _doubleBurger = MenuItem(
  id: '7c5d990a-bd1b-46c9-9571-f2a129eed342',
  name: 'تشيز برجر دبل',
  price: 85,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Favorites.instance.restore();
  });

  group('المفضلة', () {
    test('بتحفظ المتجر وبتحتفظ ببياناته', () async {
      final favorites = Favorites.instance;
      expect(favorites.isStoreSaved('burger'), isFalse);

      final saved = await favorites.toggleStore(_burger());
      expect(saved, isTrue);
      expect(favorites.isStoreSaved('burger'), isTrue);
      expect(favorites.stores.single.name, 'برجر هاوس');
      expect(favorites.stores.single.emoji, '🍔');
      expect(favorites.stores.single.store.deliveryFee, 15);
    });

    test('دوسة تانية على القلب بتشيل المتجر', () async {
      final favorites = Favorites.instance;
      await favorites.toggleStore(_burger());
      final saved = await favorites.toggleStore(_burger());
      expect(saved, isFalse);
      expect(favorites.isStoreSaved('burger'), isFalse);
      expect(favorites.isEmpty, isTrue);
    });

    test('بتحفظ الصنف مرة واحدة مهما دوس', () async {
      final favorites = Favorites.instance;
      await favorites.toggleProduct(_burger(), _doubleBurger);
      expect(favorites.products, hasLength(1));
      expect(favorites.products.single.name, 'تشيز برجر دبل');
      expect(favorites.products.single.price, 85);
      expect(favorites.products.single.storeName, 'برجر هاوس');

      // شيل وبعدين ضيف تاني: لازم يفضل صف واحد.
      await favorites.toggleProduct(_burger(), _doubleBurger);
      expect(favorites.products, isEmpty);
      await favorites.toggleProduct(_burger(), _doubleBurger);
      expect(favorites.products, hasLength(1));
    });

    test('الصنف من غير معرّف مبيتحفظش', () async {
      final favorites = Favorites.instance;
      final saved = await favorites.toggleProduct(
        _burger(),
        const MenuItem(name: 'صنف قديم', price: 10),
      );
      expect(saved, isFalse);
      expect(favorites.products, isEmpty);
    });

    test('المفضلة بتفضل بعد ما التطبيق يقفل ويفتح', () async {
      final favorites = Favorites.instance;
      await favorites.toggleStore(_burger());
      await favorites.toggleProduct(_burger(), _doubleBurger);

      // إعادة تشغيل: بنقرأ من التخزين من الأول.
      await favorites.restore();

      expect(favorites.isStoreSaved('burger'), isTrue);
      expect(favorites.isProductSaved(_doubleBurger.id), isTrue);
      expect(favorites.count, 2);
    });

    test('المفضلة بتتحفظ للحساب لوحده', () async {
      final favorites = Favorites.instance;
      await favorites.toggleStore(_burger());

      // من غير تسجيل دخول، المفتاح بيفضل بتاع الزائر، فالحفظ والقراءة
      // بيلاقوا نفس الحاجة.
      await favorites.restore();
      expect(favorites.isStoreSaved('burger'), isTrue);
    });
  });

  test('صف المتجر بيتحول ويرجع زي ما هو', () {
    final store = _burger();
    final back = HomeStore.fromRow(store.toRow());
    expect(back.id, 'burger');
    expect(back.name, 'برجر هاوس');
    expect(back.category, 'برجر');
    expect(back.emoji, '🍔');
    expect(back.rating, 4.5);
    expect(back.deliveryFee, 15);
    expect(back.deliveryTime, '20-35 د');
    expect(back.latitude, 30.5);
    expect(back.longitude, 31.0);
  });

  testWidgets('شاشة المفضلة بتفتح وبتقول إنها فاضية', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: FavoritesScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('المفضلة'), findsOneWidget);
    expect(find.text('المتاجر'), findsOneWidget);
    expect(find.text('الأصناف'), findsOneWidget);
    expect(find.text('لسه محفظتش متجر'), findsOneWidget);
  });
}
