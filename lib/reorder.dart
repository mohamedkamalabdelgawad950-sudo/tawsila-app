import 'api.dart';
import 'models/cart.dart';
import 'models/menu_item.dart';
import 'models/order_item.dart';

/// نتيجة تجهيز إعادة الطلب: الأصناف اللي لسه في المنيو بسعرها الحالي،
/// والأصناف اللي بقت مش متاحة.
class ReorderPlan {
  final List<CartLine> lines;
  final List<String> missing;

  const ReorderPlan({required this.lines, required this.missing});

  bool get isEmpty => lines.isEmpty;
  int get count => lines.fold(0, (sum, line) => sum + line.qty);
  double get subtotal => lines.fold(0.0, (sum, line) => sum + line.total);
}

/// بيقارن أصناف الطلب القديم بالمنيو الحالي: اللي لسه موجود بناخده بسعره
/// الحالي، واللي اتشال أو خلص بنقوله للعميل بدل ما نطلب حاجة مش موجودة.
///
/// الأسعار بتتقرأ من المنيو الحالي، والسيرفر بيعيد حسابها وقت الطلب زي أي
/// طلب عادي.
ReorderPlan planReorder({
  required List<OrderItem> orderItems,
  required List<MenuItem> menu,
}) {
  final byName = <String, MenuItem>{};
  for (final item in menu) {
    if (item.name.isNotEmpty) byName[item.name] = item;
  }
  final lines = <CartLine>[];
  final missing = <String>[];
  for (final old in orderItems) {
    final current = byName[old.name];
    if (current == null || !current.available) {
      missing.add(old.name);
      continue;
    }
    // لازم نحافظ على الحجم والإضافات، وإلا الصنف هيرجع بسعر الأساس.
    var variant = old.variant;
    if (variant != null) {
      final still = current.variants.any((v) => v.name == variant);
      if (!still) {
        // الحجم اللي كان مطلوب مش موجود في المنيو الحالي
        missing.add('${old.name} (${old.variant})');
        continue;
      }
    }
    final addons = <String>[];
    var addonGone = false;
    for (final a in old.addons) {
      if (current.addons.any((o) => o.name == a)) {
        addons.add(a);
      } else {
        addonGone = true;
      }
    }
    if (addonGone) {
      missing.add('${old.name} (${old.addons.join(' + ')})');
      continue;
    }
    lines.add(
      CartLine(
        name: current.name,
        price: current.unitPrice(variant: variant, addons: addons),
        qty: old.qty,
        variant: variant,
        addons: addons,
      ),
    );
  }
  return ReorderPlan(lines: lines, missing: missing);
}

/// كل اللي محتاجينه عشان نعيد الطلب: أصنافه ومتجره ورسوم توصيله.
class ReorderData {
  final ReorderPlan plan;
  final String storeId;
  final String storeName;
  final double deliveryFee;
  final double? storeLat;
  final double? storeLng;

  const ReorderData({
    required this.plan,
    required this.storeId,
    required this.storeName,
    required this.deliveryFee,
    this.storeLat,
    this.storeLng,
  });
}

/// بيجهّز إعادة الطلب من صف الطلب القديم: بيجيب المتجر والمنيو الحالي،
/// ويقارنهم بأصناف الطلب.
Future<ReorderData> loadReorder(Map<String, dynamic> order) async {
  final storeId = '${order['store_id'] ?? ''}';
  if (storeId.isEmpty) throw ApiException('order_has_no_store');

  final items = orderItemsFrom(order);
  if (items.isEmpty) throw ApiException('order_has_no_items');

  final store = await Api.instance.fetchStore(storeId);
  if (store == null || store['active'] == false) {
    throw ApiException('store_not_found');
  }

  final menuRows = await Api.instance.fetchMenu(storeId);
  final plan = planReorder(
    orderItems: items,
    menu: [for (final row in menuRows) MenuItem.fromRow(row)],
  );

  final orderStoreName = '${order['store_name'] ?? ''}';
  final storeName = '${store['name'] ?? ''}';
  return ReorderData(
    plan: plan,
    storeId: storeId,
    storeName: storeName.isEmpty ? orderStoreName : storeName,
    deliveryFee: (store['delivery_fee'] as num?)?.toDouble() ??
        (order['delivery_fee'] as num?)?.toDouble() ??
        0,
    storeLat: (store['latitude'] as num?)?.toDouble(),
    storeLng: (store['longitude'] as num?)?.toDouble(),
  );
}

/// بيحط الخطة في السلة. السلة بتتفضى الأول عشان الطلب الجديد يبقى من متجر
/// واحد زي أي طلب عادي.
void applyReorder(ReorderData data) {
  final cart = Cart.instance;
  cart.clear();
  cart.startStore(
    data.storeId,
    data.storeName,
    data.deliveryFee,
    lat: data.storeLat,
    lng: data.storeLng,
  );
  for (final line in data.plan.lines) {
    cart.add(
      line.name,
      line.price,
      qty: line.qty,
      variant: line.variant,
      addons: line.addons,
    );
  }
}
