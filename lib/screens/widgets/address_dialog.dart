import 'package:flutter/material.dart';

import '../../location.dart';
import '../../models/addresses.dart';
import '../../theme.dart';

const Color _orange = Color(0xFFFF6B00);

/// نافذة إضافة أو تعديل عنوان. بترجّع true لو العنوان اتحفظ.
Future<bool> showAddressDialog(
  BuildContext context, {
  SavedAddress? existing,
  String initialText = '',
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _AddressDialog(existing: existing, initialText: initialText),
  );
  return saved == true;
}

class _AddressDialog extends StatefulWidget {
  final SavedAddress? existing;
  final String initialText;

  const _AddressDialog({this.existing, this.initialText = ''});

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  late final TextEditingController _label =
      TextEditingController(text: widget.existing?.label ?? '');
  late final TextEditingController _text = TextEditingController(
      text: widget.existing?.text ?? widget.initialText);

  late bool _makeDefault = widget.existing?.isDefault ?? false;
  bool _saving = false;
  bool _locating = false;
  String? _error;
  String? _locationNote;

  /// مكان الدبوس المحفوظ مع العنوان.
  late double? _lat = widget.existing?.lat;
  late double? _lng = widget.existing?.lng;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _label.dispose();
    _text.dispose();
    super.dispose();
  }

  /// بياخد موقع الجهاز دلوقتي ويحفظه مع العنوان.
  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationNote = null;
    });
    final result = await locateDevice();
    if (!mounted) return;
    final position = result.position;
    setState(() {
      _locating = false;
      if (position == null) {
        _locationNote = 'مقدرناش نحدد موقعك. اتأكد من إذن الموقع وجرب تاني.';
        return;
      }
      _lat = position.latitude;
      _lng = position.longitude;
      _locationNote = 'الموقع اتحدد واتحفظ مع العنوان.';
    });
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.length < Addresses.minTextLength) {
      setState(() => _error = 'اكتب عنوان واضح: الشارع والمنطقة ورقم العمارة.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    if (_isEdit) {
      final ok = await Addresses.instance.update(
        widget.existing!.id,
        label: _label.text,
        text: text,
        lat: _lat,
        lng: _lng,
        clearPin: _lat == null && _lng == null,
      );
      if (!ok) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _error = 'اكتب عنوان واضح: الشارع والمنطقة ورقم العمارة.';
        });
        return;
      }
      if (_makeDefault && !widget.existing!.isDefault) {
        await Addresses.instance.setDefault(widget.existing!.id);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
      return;
    }

    final address = await Addresses.instance.add(
      label: _label.text,
      text: text,
      lat: _lat,
      lng: _lng,
      makeDefault: _makeDefault,
    );
    if (!mounted) return;
    if (address == null) {
      setState(() {
        _saving = false;
        _error = 'اكتب عنوان واضح: الشارع والمنطقة ورقم العمارة.';
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final hasLocation = _lat != null && _lng != null;
    return AlertDialog(
      title: Text(_isEdit ? 'تعديل العنوان' : 'عنوان جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _label,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'اسم العنوان',
                hintText: 'البيت، الشغل...',
                prefixIcon: Icon(Icons.bookmark_border),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'العنوان',
                hintText: 'الشقة، الشارع، المنطقة، وأقرب علامة مميزة',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryInk,
                  side: BorderSide(color: _orange.withValues(alpha: 0.6)),
                ),
                icon: _locating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(hasLocation ? Icons.my_location : Icons.add_location,
                        size: 18),
                label: Text(
                  _locating
                      ? 'بنجيب موقعك...'
                      : (hasLocation
                          ? 'تحديث مكان الدبوس'
                          : 'استخدم موقعي الحالي'),
                ),
              ),
            ),
            if (hasLocation)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _lat = null;
                            _lng = null;
                            _locationNote = null;
                          }),
                  icon: const Icon(Icons.location_off, size: 18),
                  label: const Text('امسح الدبوس'),
                  style: TextButton.styleFrom(foregroundColor: Colors.black54),
                ),
              ),
            if (_locationNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    _locationNote!,
                    style: TextStyle(
                      fontSize: 12,
                      color: hasLocation ? _orange : Colors.redAccent,
                    ),
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  _error!,
                  style:
                      const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                ),
              ),
            ],
            if (!_isEdit || !widget.existing!.isDefault)
              CheckboxListTile(
                value: _makeDefault,
                onChanged: (value) =>
                    setState(() => _makeDefault = value == true),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: _orange,
                title: const Text('خليه العنوان الافتراضي',
                    style: TextStyle(fontSize: 13.5)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.text),
                )
              : const Text('احفظ'),
        ),
      ],
    );
  }
}
