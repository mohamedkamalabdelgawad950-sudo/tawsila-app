import 'package:flutter/material.dart';
import '../api.dart';
import '../models/cart.dart';
import '../models/menu_item.dart';
import '../upsell.dart';
import 'checkout_screen.dart';
import '../theme.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  /// منيو المتجر اللي السلة منه، بنستخدمه للاقتراحات بس.
  List<MenuItem> _menu = const [];

  @override
  void initState() {
    super.initState();
    _loadMenu();
  }

  /// بنجيب المنيو مرة واحدة لما السلة تتفتح. لو فشل الطلب، مفيش اقتراحات
  /// وخلاص: الاقتراح حاجة زيادة، مش شرط لإتمام الطلب.
  Future<void> _loadMenu() async {
    final storeId = Cart.instance.storeId;
    if (storeId == null || storeId.isEmpty) return;
    try {
      final rows = await Api.instance.fetchMenu(storeId);
      if (!mounted) return;
      setState(() {
        _menu = [for (final row in rows) MenuItem.fromRow(row)];
      });
    } catch (_) {
      // مش مشكلة، بنكمل من غير اقتراحات.
    }
  }

  /// الاقتراحات حسب اللي في السلة دلوقتي، فلو العميل شال حاجة بترجع تاني.
  List<MenuItem> _upsells(Cart cart) {
    if (_menu.isEmpty) return const <MenuItem>[];
    return pickUpsells(
      _menu,
      cartIds: {
        for (final line in cart.lines)
          if (line.id.isNotEmpty) line.id,
      },
      cartNames: {for (final line in cart.lines) line.name.trim()},
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildAppTheme(),
      child: Scaffold(
      appBar: AppBar(
        title: const Text('السلة'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
      ),
      body: ListenableBuilder(
        listenable: Cart.instance,
        builder: (context, _) {
          final cart = Cart.instance;
          if (cart.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shopping_cart_outlined,
                        size: 72, color: Colors.grey),
                    const SizedBox(height: 12),
                    const Text('السلة فاضية',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    const Text('لسه مضفتش حاجة. اختار متجر وابدأ تطلب.',
                        style: TextStyle(color: Colors.grey)),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('اتفرج على المتاجر'),
                    ),
                  ],
                ),
              ),
            );
          }

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(AppSpace.page),
                  children: [
                    _storeCard(context, cart),
                    if (_upsells(cart).isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _upsellCard(context, _upsells(cart)),
                    ],
                    const SizedBox(height: 12),
                    _totalsCard(cart),
                  ],
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: FilledButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CheckoutScreen()),
                      );
                    },
                    child: const Text('إتمام الطلب'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ));
  }

  Widget _storeCard(BuildContext context, Cart cart) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: AppElevation.cardBorder,
        boxShadow: AppElevation.card,
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.storefront, size: 20, color: AppColors.primaryInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cart.storeName,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: AppColors.line),
          for (final line in cart.lines) _line(context, line),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, CartLine line) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.name,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                if (line.optionsLabel.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      line.optionsLabel,
                      style: const TextStyle(fontSize: 12, color: AppColors.primaryInk),
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  '${money(line.price)} × ${line.qty} = ${money(line.total)} ج.م',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                _noteLine(context, line),
              ],
            ),
          ),
          _stepper(line),
          IconButton(
            tooltip: 'شيل من السلة',
            onPressed: () => Cart.instance.remove(line.key),
            icon: const Icon(Icons.close, size: 18, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  /// ملاحظة السطر: بتتعرض لو موجودة، وبتتعدل من هنا قبل الطلب.
  Widget _noteLine(BuildContext context, CartLine line) {
    final note = line.noteLabel;
    return InkWell(
      onTap: () => _editNote(context, line),
      borderRadius: BorderRadius.circular(AppRadius.inner),
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: Row(
          children: [
            Icon(note.isEmpty ? Icons.add_comment_outlined : Icons.edit_note,
                size: 15, color: AppColors.primaryInk),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                note.isEmpty ? 'أضف ملاحظة (من غير بصل مثلًا)' : note,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppColors.primaryInk,
                  fontWeight:
                      note.isEmpty ? FontWeight.w400 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// نافذة كتابة الملاحظة. السيرفر بيقصّها على ١٢٠ حرف، فبنحدها هنا كمان
  /// عشان العميل يشوف الحد قبل ما يكتب لا بعده.
  Future<void> _editNote(BuildContext context, CartLine line) async {
    final controller = TextEditingController(text: line.noteLabel);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ملاحظة على الصنف'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('بتوصل للمتجر مع الطلب: ${line.name}',
                style: AppText.caption),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 120,
              maxLines: 2,
              minLines: 1,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                hintText: 'من غير بصل، شطة زيادة…',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const Text('امسح الملاحظة'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    Cart.instance.setNote(line.key, result);
  }

  Widget _stepper(CartLine line) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1E5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                Cart.instance.setQty(line.key, line.qty - 1),
            icon: const Icon(Icons.remove, size: 16, color: AppColors.primaryInk),
          ),
          Text('${line.qty}',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                Cart.instance.setQty(line.key, line.qty + 1),
            icon: const Icon(Icons.add, size: 16, color: AppColors.primaryInk),
          ),
        ],
      ),
    );
  }

  /// «اشتري كمان»: أصناف من نفس المتجر، ضغطة واحدة وبتتحط في السلة.
  Widget _upsellCard(BuildContext context, List<MenuItem> items) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: AppElevation.cardBorder,
        boxShadow: AppElevation.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.add_shopping_cart,
                  size: 18, color: AppColors.primaryInk),
              const SizedBox(width: 8),
              const Text('اشتري كمان',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(
                'من ${Cart.instance.storeName}',
                style: const TextStyle(fontSize: 11.5, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in items) ...[
                  _upsellChip(item),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _upsellChip(MenuItem item) {
    return Container(
      width: 152,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7F1),
        borderRadius: BorderRadius.circular(AppRadius.inner),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${money(item.price)} ج.م',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const Spacer(),
              SizedBox(
                height: 28,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => Cart.instance
                      .add(item.name, item.price, id: item.id),
                  child: const Text('إضافة',
                      style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _totalsCard(Cart cart) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: AppElevation.cardBorder,
        boxShadow: AppElevation.card,
      ),
      child: Column(
        children: [
          _row('المجموع الفرعي', '${money(cart.subtotal)} ج.م'),
          _row('التوصيل', '${money(cart.deliveryFee)} ج.م'),
          const Divider(height: 18),
          _row('الإجمالي', '${money(cart.total)} ج.م', bold: true),
          if (cart.storeLat != null && cart.storeLng != null) ...[
            const SizedBox(height: 8),
            Text(
              'رسوم التوصيل النهائية بتتحسب حسب المسافة وقت تأكيد الطلب.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    final style = TextStyle(
      fontSize: bold ? 15 : 13.5,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: bold ? Colors.black87 : Colors.black54,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Text(value,
              style: bold
                  ? style.copyWith(color: AppColors.primaryInk)
                  : style),
        ],
      ),
    );
  }
}
