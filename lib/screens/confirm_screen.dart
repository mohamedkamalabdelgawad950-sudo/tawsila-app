import 'package:flutter/material.dart';
import '../theme.dart';
import '../api.dart';
import '../delivery.dart';

class PlacedOrder {
  final String orderId;
  final String storeName;
  final String orderNumber;
  final String address;
  final String payment;
  final double total;
  final int itemCount;
  final double? distanceKm;
  final bool feeFromDistance;

  const PlacedOrder({
    required this.storeName,
    required this.orderNumber,
    required this.address,
    required this.payment,
    required this.total,
    required this.itemCount,
    this.orderId = '',
    this.distanceKm,
    this.feeFromDistance = false,
  });
}

class ConfirmScreen extends StatefulWidget {
  final PlacedOrder order;

  const ConfirmScreen({super.key, required this.order});

  @override
  State<ConfirmScreen> createState() => _ConfirmScreenState();
}

class _ConfirmScreenState extends State<ConfirmScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  String _code = '';
  bool _loadingCode = true;
  String? _codeError;
  bool _cancelled = false;
  bool _cancelling = false;

  PlacedOrder get order => widget.order;

  @override
  void initState() {
    super.initState();
    _loadCode();
  }

  Future<void> _loadCode() async {
    if (order.orderId.isEmpty) {
      setState(() {
        _loadingCode = false;
        _codeError = 'مش لاقيين رقم الطلب.';
      });
      return;
    }
    setState(() {
      _loadingCode = true;
      _codeError = null;
    });
    try {
      final code = await Api.instance.deliveryCode(order.orderId);
      if (!mounted) return;
      setState(() {
        _code = code;
        _loadingCode = false;
        _codeError = code.isEmpty ? 'الكود مش جاهز دلوقتي.' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCode = false;
        _codeError = arabicError(e);
      });
    }
  }

  /// إلغاء الطلب: مسموح بس طول ما المتجر مستلمهوش. السيرفر هو اللي بيقرر.
  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الطلب؟'),
        content: const Text(
          'لو المتجر استلم الطلب خلاص مش هينفع يتلغي من التطبيق. متأكد؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إلغاء الطلب'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _cancelling = true);
    try {
      await Api.instance.cancelOrder(order.orderId);
      if (!mounted) return;
      setState(() {
        _cancelled = true;
        _cancelling = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إلغاء الطلب')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      final msg = e.toString();
      final tooLate = msg.contains('too_late:');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tooLate
              ? 'المتجر استلم الطلب خلاص، مش هينفع يتلغي من التطبيق. كلم المتجر.'
              : arabicError(e)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: _cancelled
                      ? Colors.red.shade50
                      : const Color(0xFFFFF1E5),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _cancelled ? Icons.cancel_outlined : Icons.check,
                  size: 46,
                  color: _cancelled ? Colors.red.shade600 : _orange,
                ),
              ),
              const SizedBox(height: 18),
              Text(_cancelled ? 'تم إلغاء الطلب' : 'تم استلام طلبك',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                _cancelled
                    ? 'طلبك اتلغى ومش هيتبعت للمتجر.'
                    : 'طلبك وصل لـ${order.storeName} وهنبدأ نحضره حالاً.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 18),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1E5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('رقم الطلب ',
                        style: TextStyle(fontSize: 14, color: Colors.black54)),
                    Text('#${order.orderNumber}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!_cancelled) _codeCard(),
              const SizedBox(height: 18),
              Container(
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
                    _row('المتجر', order.storeName),
                    _row('الأصناف', '${order.itemCount} صنف'),
                    if (order.distanceKm != null)
                      _row('المسافة', distanceLabel(order.distanceKm!)),
                    _row('العنوان', order.address),
                    _row('الدفع', order.payment),
                    const Divider(height: 18),
                    _row('الإجمالي', '${money(order.total)} ج.م', bold: true),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              if (!_cancelled) ...[
                TextButton(
                  onPressed: _cancelling ? null : _cancel,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade600,
                  ),
                  child: _cancelling
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('إلغاء الطلب'),
                ),
                const SizedBox(height: 4),
              ],
              FilledButton(
                onPressed: () {
                  Navigator.popUntil(context, (route) => route.isFirst);
                },
                child: const Text('رجوع للرئيسية'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// كود التسليم: العميل بس اللي بيشوفه، والمندوب لازم يسمعه منه عشان يقفل
  /// الطلب. التطبيق مش بيبعته للمندوب ولا للتاجر.
  Widget _codeCard() {
    if (_loadingCode) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFFD9B8)),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text('بنجهز كود التسليم…',
                style: TextStyle(fontSize: 13, color: Colors.black54)),
          ],
        ),
      );
    }
    if (_code.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          children: [
            Text(_codeError ?? 'مقدرناش نجيب كود التسليم دلوقتي.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.black54)),
            const SizedBox(height: 8),
            TextButton(onPressed: _loadCode, child: const Text('جرب تاني')),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD9B8)),
      ),
      child: Column(
        children: [
          const Text('كود التسليم',
              style: TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 6),
          Text(
            _code,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              letterSpacing: 10,
              color: AppColors.primaryInk,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'قول الكود ده للمندوب لما يوصلك. من غيره الطلب مش بيتقفل.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: bold ? 15 : 13.5,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  color: bold ? Colors.black87 : Colors.black54)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.left,
              style: TextStyle(
                  fontSize: bold ? 15 : 13.5,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  color: bold ? _orange : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}
