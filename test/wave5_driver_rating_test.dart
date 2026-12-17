import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawsila/models/rated_orders.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('تقييم المندوب منفصل عن تقييم المتجر', () async {
    SharedPreferences.setMockInitialValues({});
    final store = RatedOrders.instance;
    final driver = RatedOrders.drivers;
    await store.ensureLoaded();
    await driver.ensureLoaded();

    await store.add('order-1');
    expect(store.contains('order-1'), isTrue);
    // قيّم المتجر بس: زرار المندوب لازم يفضل ظاهر.
    expect(driver.contains('order-1'), isFalse);

    await driver.add('order-1');
    expect(driver.contains('order-1'), isTrue);
    // ومفيش تسريب في الاتجاه التاني.
    expect(driver.contains('order-2'), isFalse);
    expect(store.contains('order-2'), isFalse);
  });

  test('كل تقييم بيتحفظ في مفتاحه', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('rated_order_ids_v1'), contains('order-1'));
    expect(prefs.getStringList('rated_driver_order_ids_v1'), contains('order-1'));
  });
}
