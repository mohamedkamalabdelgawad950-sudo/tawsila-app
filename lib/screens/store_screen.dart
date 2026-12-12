import 'package:flutter/material.dart';
import '../data/menu_data.dart';
import '../models/menu_item.dart';

class StoreScreen extends StatefulWidget {
  final String storeId;
  final String storeName;

  const StoreScreen({
    super.key,
    required this.storeId,
    required this.storeName,
  });

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  List<MenuItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    loadMenu();
  }

  Future<void> loadMenu() async {
    // TODO: المنيو بييجي من Supabase من خلال loadMenuItems في data/menu_data.dart
    final items = await loadMenuItems(widget.storeId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  /// بيجمع الأصناف تحت تصنيفاتها بنفس الترتيب اللي جاي بيه المنيو.
  List<MapEntry<String, List<MenuItem>>> get _groupedItems {
    final order = <String>[];
    final groups = <String, List<MenuItem>>{};
    for (final item in _items) {
      final key = item.category.trim().isEmpty ? 'المنيو' : item.category;
      if (!groups.containsKey(key)) {
        order.add(key);
        groups[key] = <MenuItem>[];
      }
      groups[key]!.add(item);
    }
    return [for (final key in order) MapEntry(key, groups[key]!)];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.storeName),
        backgroundColor: _orange,
        foregroundColor: Colors.white,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.storefront, size: 80, color: _orange),
            const SizedBox(height: 16),
            Text(
              widget.storeName,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'منيو المتجر قريباً',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    final groups = _groupedItems;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final group in groups) ...[
          _categoryHeader(group.key, group.value.length),
          for (final item in group.value) _menuItemCard(item),
        ],
      ],
    );
  }

  Widget _categoryHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: _orange,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count صنف',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _menuItemCard(MenuItem item) {
    final enabled = item.available;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: enabled ? Colors.black87 : Colors.grey,
                  ),
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey,
                      height: 1.4,
                    ),
                  ),
                ],
                if (!enabled) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'غير متوفر',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${item.price.toStringAsFixed(0)} ج.م',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: enabled ? _orange : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
