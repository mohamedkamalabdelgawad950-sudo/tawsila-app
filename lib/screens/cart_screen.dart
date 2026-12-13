import 'package:flutter/material.dart';
import '../api.dart';
import '../models/cart.dart';
import 'checkout_screen.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  static const Color _orange = Color(0xFFFF6B00);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('السلة'),
        backgroundColor: _orange,
        foregroundColor: Colors.white,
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
                  padding: const EdgeInsets.all(16),
                  children: [
                    _storeCard(cart),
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
    );
  }

  Widget _storeCard(Cart cart) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.storefront, size: 20, color: _orange),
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
          const Divider(height: 20),
          for (final line in cart.lines) _line(line),
        ],
      ),
    );
  }

  Widget _line(CartLine line) {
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
                      style: const TextStyle(fontSize: 12, color: _orange),
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  '${money(line.price)} × ${line.qty} = ${money(line.total)} ج.م',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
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
            icon: const Icon(Icons.remove, size: 16, color: _orange),
          ),
          Text('${line.qty}',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                Cart.instance.setQty(line.key, line.qty + 1),
            icon: const Icon(Icons.add, size: 16, color: _orange),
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
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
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
                  ? style.copyWith(color: _orange)
                  : style),
        ],
      ),
    );
  }
}
