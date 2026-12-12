import 'package:flutter/material.dart';
import '../api.dart';
import '../delivery.dart';

class PlacedOrder {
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
    this.distanceKm,
    this.feeFromDistance = false,
  });
}

class ConfirmScreen extends StatelessWidget {
  final PlacedOrder order;

  const ConfirmScreen({super.key, required this.order});

  static const Color _orange = Color(0xFFFF6B00);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFF1E5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, size: 46, color: _orange),
              ),
              const SizedBox(height: 18),
              const Text('تم استلام طلبك',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                'طلبك وصل لـ${order.storeName} وهنبدأ نحضره حالاً.',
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
              const SizedBox(height: 22),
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
              FilledButton(
                onPressed: () {
                  Navigator.popUntil(context, (route) => route.isFirst);
                },
                child: const Text('رجوع للرئيسية'),
              ),
            ],
          ),
        ),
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
