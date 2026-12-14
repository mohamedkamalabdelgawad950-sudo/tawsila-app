import 'package:flutter/material.dart';
import '../../theme.dart';
import 'package:flutter/services.dart';

import '../../referral.dart';
import '../../share.dart';

const Color _orange = Color(0xFFFF6B00);

/// كارت كود الإحالة: بيعرض الكود، وبيسمح بنسخه أو مشاركته على واتساب.
class ReferralCard extends StatelessWidget {
  final String code;

  const ReferralCard({super.key, required this.code});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتنسخ الكود')),
    );
  }

  Future<void> _share(BuildContext context) async {
    final opened = await shareToWhatsApp(Referral.shareMessage(code: code));
    if (!context.mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('مقدرناش نفتح واتساب. اتأكد إنه متسطب وجرب تاني.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.card_giftcard, color: AppColors.primaryInk, size: 20),
                SizedBox(width: 8),
                Text('كود الإحالة',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1E5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                code,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                  color: AppColors.primaryInk,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'شارك الكود مع أصحابك. اللي يعمل حساب بيه بيتسجل إنه جاي منك.',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _copy(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryInk,
                      side: const BorderSide(color: _orange),
                    ),
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('انسخ'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('شارك'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
