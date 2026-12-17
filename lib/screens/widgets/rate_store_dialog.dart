import 'package:flutter/material.dart';

import '../../api.dart';

/// نافذة تقييم المتجر بعد ما الطلب يتسلّم.
/// بترجع عدد النجوم لو العميل قيّم، أو null لو قفل النافذة.
Future<int?> showRateStoreDialog(
  BuildContext context, {
  required String storeName,
  required String orderNumber,
  required Future<void> Function(int stars, String? comment) onSubmit,
  String? title,
  String? subtitle,
}) {
  return showDialog<int>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _RateDialog(
      storeName: storeName,
      orderNumber: orderNumber,
      onSubmit: onSubmit,
      title: title,
      subtitle: subtitle,
    ),
  );
}

class _RateDialog extends StatefulWidget {
  final String storeName;
  final String orderNumber;
  final Future<void> Function(int stars, String? comment) onSubmit;
  final String? title;
  final String? subtitle;

  const _RateDialog({
    required this.storeName,
    required this.orderNumber,
    required this.onSubmit,
    this.title,
    this.subtitle,
  });

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  static const Color _orange = Color(0xFFFF6B00);

  final _comment = TextEditingController();
  int _stars = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_stars < 1) {
      setState(() => _error = 'اختار عدد النجوم الأول.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final text = _comment.text.trim();
      await widget.onSubmit(_stars, text.isEmpty ? null : text);
      if (!mounted) return;
      Navigator.pop(context, _stars);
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
    return AlertDialog(
      title: Text(widget.title ?? 'إيه رأيك في ${widget.storeName}؟'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.subtitle ??
                'طلب #${widget.orderNumber} وصل. قيّم تجربتك عشان تساعد الناس.',
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: _busy ? null : () => setState(() => _stars = i),
                  iconSize: 34,
                  tooltip: '$i نجوم',
                  icon: Icon(
                    i <= _stars ? Icons.star : Icons.star_border,
                    color: i <= _stars ? _orange : Colors.black26,
                  ),
                ),
            ],
          ),
          TextField(
            controller: _comment,
            maxLines: 2,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'تعليق (اختياري)',
              counterText: '',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: TextStyle(fontSize: 12.5, color: Colors.red.shade700)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('بعدين'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('ابعت التقييم'),
        ),
      ],
    );
  }
}
