import 'package:flutter/material.dart';
import '../data/home_mock_data.dart';
import '../models/home_store.dart';
import 'store_screen.dart';
import 'widgets/search_bar_widget.dart';
import 'widgets/category_strip.dart';
import 'widgets/section_header.dart';
import 'widgets/store_card_small.dart';
import 'widgets/store_card_large.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String? _selectedCategory;
  List<HomeStore> _stores = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    loadStores();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> loadStores() async {
    // TODO: اقرأ المتاجر من Supabase هنا بدل kStores
    // deliveryTime هيتكوّن من delivery_min_minutes و delivery_max_minutes بالشكل '${min}-${max} د' (مفيش عمود deliveryTime في جدول stores)
    setState(() {
      _stores = List.from(kStores);
      _loading = false;
    });
  }

  String _normalizeArabic(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');
  }

  bool _matchesSearch(HomeStore store, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (_normalizeArabic(store.name).contains(normalizedQuery)) return true;
    for (final p in store.productNames) {
      if (_normalizeArabic(p).contains(normalizedQuery)) return true;
    }
    return false;
  }

  List<HomeStore> get _filteredStores {
    final q = _normalizeArabic(_search);
    return _stores.where((s) {
      final matchSearch = _matchesSearch(s, q);
      final matchCat =
          _selectedCategory == null || s.category == _selectedCategory;
      return matchSearch && matchCat;
    }).toList();
  }

  void _openStore(HomeStore store) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoreScreen(
          storeId: store.id,
          storeName: store.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SearchBarWidget(
              controller: _searchController,
              onChanged: (v) => setState(() => _search = v),
            ),
            CategoryStrip(
              categories: kCategories,
              selectedKey: _selectedCategory,
              onSelect: (key) => setState(() {
                _selectedCategory = key.isEmpty ? null : key;
              }),
            ),
            const Divider(height: 1),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final isSearching = _search.trim().isNotEmpty;

    if (isSearching) {
      final results = _filteredStores;
      if (results.isEmpty) {
        return const Center(child: Text('مفيش نتائج'));
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: results.length,
        itemBuilder: (_, i) {
          final s = results[i];
          return StoreCardLarge(
            store: s,
            onTap: () => _openStore(s),
          );
        },
      );
    }

    if (_selectedCategory != null) {
      final stores = _filteredStores;
      if (stores.isEmpty) {
        return const Center(child: Text('مفيش متاجر في التصنيف ده'));
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: stores.length,
        itemBuilder: (_, i) {
          final s = stores[i];
          return StoreCardLarge(
            store: s,
            onTap: () => _openStore(s),
          );
        },
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final cat in kCategories) _buildSection(cat),
      ],
    );
  }

  Widget _buildSection(HomeCategory cat) {
    final stores = _stores.where((s) => s.category == cat.key).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: cat.label),
        SizedBox(
          height: 195,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: stores.isEmpty ? 2 : stores.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              if (stores.isEmpty) {
                if (i == 0) return const _ComingSoonCard();
                return _SeeAllCard(
                  onTap: () =>
                      setState(() => _selectedCategory = cat.key),
                );
              }
              if (i < stores.length) {
                final s = stores[i];
                return StoreCardSmall(
                  store: s,
                  onTap: () => _openStore(s),
                );
              }
              return _SeeAllCard(
                onTap: () =>
                    setState(() => _selectedCategory = cat.key),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 165,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule, color: Colors.grey, size: 32),
            SizedBox(height: 8),
            Text(
              'قريباً',
              style: TextStyle(
                color: Colors.grey,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeeAllCard extends StatelessWidget {
  final VoidCallback onTap;
  const _SeeAllCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 120,
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1E5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFFF6B00),
            width: 1.2,
          ),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.arrow_back_ios_new,
                color: Color(0xFFFF6B00), size: 24),
            SizedBox(height: 8),
            Text(
              'شوف الكل',
              style: TextStyle(
                color: Color(0xFFFF6B00),
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
