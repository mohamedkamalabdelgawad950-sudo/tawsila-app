import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api.dart';
import '../models/cart.dart';
import 'auth_screen.dart';
import 'confirm_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const Color _orange = Color(0xFFFF6B00);
  static const String _addressKey = 'td_address';

  final TextEditingController _address = TextEditingController();
  final TextEditingController _phone = TextEditingController();

  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _phone.text = Api.instance.profile?.phone ?? '';
    _loadAddress();
  }

  Future<void> _loadAddress() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_addressKey) ?? '';
    if (!mounted) return;
    setState(() => _address.text = saved);
  }

  @override
  void dispose() {
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cart = Cart.instance;
    final address = _address.text.trim();
    final phone = normalizeEgyptPhone(_phone.text);

    if (address.length < 6) {
      setState(() => _error = 'اكتب عنوان واضح: الشارع والمنطقة ورقم العمارة.');
      return;
    }
    if (phone == null) {
      setState(() => _error = 'اكتب رقم موبايل مصري صح، مثال 01012345678');
      return;
    }
    if (cart.isEmpty) {
      setState(() => _error = 'السلة فاضية.');
      return;
    }

    setState(() {
      _error = null;
      _busy = true;
    });

    try {
      if (!Api.instance.isLoggedIn) {
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => AuthScreen(initialPhone: phone),
          ),
        );
        if (ok != true) {
          if (mounted) setState(() => _busy = false);
          return;
        }
        if (!mounted) return;
        // بنسيب الرقم اللي العميل كتبه زي ما هو، وبنستخدم رقم الحساب بس لو
        // الخانة فاضية. قبل كده كان رقم الحساب بيمسح الرقم اللي اتكتب،
        // وكان الزر بيوقف من غير أي رسالة.
        if (_phone.text.trim().isEmpty) {
          _phone.text = Api.instance.profile?.phone ?? '';
        }
        if (normalizeEgyptPhone(_phone.text) == null) {
          setState(() {
            _busy = false;
            _error = 'اكتب رقم موبايل مصري صح، مثال 01012345678';
          });
          return;
        }
      }

      final orderPhone = normalizeEgyptPhone(_phone.text) ?? phone;
      if ((Api.instance.profile?.phone ?? '') != orderPhone) {
        await Api.instance.savePhone(orderPhone);
      }

      final row = await Api.instance.placeOrder(
        storeId: cart.storeId!,
        address: address,
        paymentMethod: 'cash',
        items: [
          for (final line in cart.lines) {'name': line.name, 'qty': line.qty},
        ],
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_addressKey, address);

      if (!mounted) return;
      final placed = PlacedOrder(
        storeName: '${row['store_name'] ?? cart.storeName}',
        orderNumber: '${row['order_number'] ?? ''}',
        address: '${row['address'] ?? address}',
        payment: 'كاش عند الاستلام',
        total: (row['total'] as num?)?.toDouble() ?? cart.total,
        itemCount: cart.count,
      );
      cart.clear();
      // بنقفل صفحات السلة والطلب، فالرجوع من شاشة التأكيد بيرجع للرئيسية
      // مش لسلة فاضية.
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => ConfirmScreen(order: placed)),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = arabicError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = Cart.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('إتمام الطلب'),
        backgroundColor: _orange,
        foregroundColor: Colors.white,
      ),
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          if (cart.isEmpty) {
            return const Center(child: Text('السلة فاضية.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('الطلب من ${cart.storeName}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              _label('عنوان التوصيل'),
              TextField(
                controller: _address,
                minLines: 2,
                maxLines: 3,
                decoration:
                    _decoration('الشقة، الشارع، المنطقة، وأقرب علامة مميزة'),
              ),
              const SizedBox(height: 14),
              _label('رقم الموبايل'),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: _decoration('01xxxxxxxxx'),
              ),
              const SizedBox(height: 18),
              _label('طريقة الدفع'),
              _paymentOption(),
              const SizedBox(height: 18),
              _summary(cart),
              const SizedBox(height: 10),
              const Text(
                'السعر النهائي بيتحسب في السيرفر من أسعار المنيو الحقيقية وقت تأكيد الطلب.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          if (cart.isEmpty) return const SizedBox.shrink();
          return SafeArea(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_error != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: 13),
                      ),
                    ),
                  ],
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('تأكيد الطلب'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(fontSize: 13, color: Colors.black54)),
      );

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
      );

  Widget _paymentOption() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _orange, width: 1.2),
      ),
      child: Row(
        children: [
          const Text('💵', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('كاش عند الاستلام',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                SizedBox(height: 2),
                Text('تدفع للمندوب لما الطلب يوصلك',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              color: _orange,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check, size: 13, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _summary(Cart cart) {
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
          for (final line in cart.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${line.name} ×${line.qty}',
                        style: const TextStyle(fontSize: 13.5)),
                  ),
                  Text('${money(line.total)} ج.م',
                      style: const TextStyle(fontSize: 13.5)),
                ],
              ),
            ),
          const Divider(height: 18),
          _sumRow('التوصيل', '${money(cart.deliveryFee)} ج.م'),
          _sumRow('الإجمالي', '${money(cart.total)} ج.م', bold: true),
        ],
      ),
    );
  }

  Widget _sumRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: bold ? 15 : 13.5,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  color: bold ? Colors.black87 : Colors.black54)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontSize: bold ? 15 : 13.5,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  color: bold ? _orange : Colors.black87)),
        ],
      ),
    );
  }
}
