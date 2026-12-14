import 'package:flutter/material.dart';

import '../models/addresses.dart';
import '../theme.dart';
import 'widgets/address_dialog.dart';

const Color _orange = Color(0xFFFF6B00);

/// العناوين المحفوظة: إضافة، حذف، وتحديد الافتراضي.
class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final saved = await showAddressDialog(context);
    if (!context.mounted || !saved) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ العنوان')),
    );
  }

  Future<void> _edit(BuildContext context, SavedAddress address) async {
    final saved = await showAddressDialog(context, existing: address);
    if (!context.mounted || !saved) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تعديل العنوان')),
    );
  }

  Future<void> _delete(BuildContext context, SavedAddress address) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحذف العنوان ده؟'),
        content: Text(address.text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await Addresses.instance.remove(address.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتحذف')),
    );
  }

  Future<void> _makeDefault(BuildContext context, SavedAddress address) async {
    await Addresses.instance.setDefault(address.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${address.label} بقى العنوان الافتراضي')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('العناوين المحفوظة'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
      ),
      body: ListenableBuilder(
        listenable: Addresses.instance,
        builder: (context, _) {
          final items = Addresses.instance.all;
          if (items.isEmpty) return _empty();
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _card(context, items[i]),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: () => _add(context),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('أضف عنوان'),
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.location_off_outlined, size: 56, color: Colors.black26),
            SizedBox(height: 12),
            Text('لسه مفيش عناوين محفوظة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            SizedBox(height: 6),
            Text(
              'احفظ عنوانك مرة واحدة، وبعد كده تختاره بضغطة وقت الطلب.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, SavedAddress address) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: Icon(
          address.isDefault ? Icons.star : Icons.location_on_outlined,
          color: AppColors.primaryInk,
        ),
        title: Row(
          children: [
            Text(
              address.label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (address.isDefault) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1E5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'افتراضي',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.primaryInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(address.text),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  address.hasLocation
                      ? Icons.my_location
                      : Icons.location_off_outlined,
                  size: 13,
                  color: address.hasLocation ? _orange : Colors.grey,
                ),
                const SizedBox(width: 4),
                Text(
                  address.hasLocation
                      ? 'مكان الدبوس محفوظ مع العنوان'
                      : 'من غير مكان دبوس',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: address.hasLocation ? _orange : Colors.grey,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'خيارات العنوان',
          onSelected: (value) {
            if (value == 'edit') _edit(context, address);
            if (value == 'default') _makeDefault(context, address);
            if (value == 'delete') _delete(context, address);
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'edit',
              child: Text('تعديل'),
            ),
            if (!address.isDefault)
              const PopupMenuItem(
                value: 'default',
                child: Text('خليه الافتراضي'),
              ),
            const PopupMenuItem(
              value: 'delete',
              child: Text('حذف', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      ),
    );
  }
}
