import 'package:flutter/material.dart';
import '../../theme.dart';

import '../../api.dart';
import '../../models/cart.dart';
import '../../reorder.dart';
import '../cart_screen.dart';

const Color _orange = Color(0xFFFF6B00);

/// زر «اطلب تاني»: بيجيب أصناف الطلب القديم من المنيو الحالي ويحطها في
/// السلة، وبعدها بيفتح السلة عشان العميل يراجع قبل التأكيد.
class ReorderButton extends StatefulWidget {
  final Map<String, dynamic> order;

  /// الزر المميز (في تفاصيل الطلب) ولا العادي (في قائمة الطلبات).
  final bool filled;

  const ReorderButton({super.key, required this.order, this.filled = false});

  @override
  State<ReorderButton> createState() => _ReorderButtonState();
}

class _ReorderButtonState extends State<ReorderButton> {
  bool _busy = false;

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await loadReorder(widget.order);
      if (!mounted) return;
      if (data.plan.isEmpty) {
        _snack('الأصناف اللي في الطلب ده مش متاحة دلوقتي.');
        return;
      }
      if (!Cart.instance.isSameStore(data.storeId)) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('السلة فيها حاجة من متجر تاني'),
            content: Text(
                'لو طلبت من ${data.storeName} السلة القديمة هتتمسح. تحب نكمل؟'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('لا'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('امسح وضيف'),
              ),
            ],
          ),
        );
        if (ok != true) return;
      }
      applyReorder(data);
      if (!mounted) return;
      if (data.plan.missing.isNotEmpty) {
        _snack('مش متاح دلوقتي وشلناه: ${data.plan.missing.join('، ')}');
      }
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CartScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      _snack(arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = _busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.replay, size: 18);

    if (widget.filled) {
      return FilledButton.icon(
        onPressed: _busy ? null : _run,
        icon: icon,
        label: const Text('اطلب تاني'),
      );
    }
    return OutlinedButton.icon(
      onPressed: _busy ? null : _run,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primaryInk,
        side: const BorderSide(color: _orange),
        visualDensity: VisualDensity.compact,
      ),
      icon: icon,
      label: const Text('اطلب تاني'),
    );
  }
}
