import 'dart:async';

import 'package:flutter/material.dart';
import '../api.dart';
import '../data/home_mock_data.dart';
import '../models/cart.dart';
import '../models/favorites.dart';
import '../models/home_store.dart';
import 'cart_screen.dart';
import 'auth_screen.dart';
import 'favorites_screen.dart';
import 'profile_screen.dart';
import '../push.dart';
import 'my_orders_screen.dart';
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
  List<HomeStore> _stores = const [];
  bool _loading = true;
  String? _error;
  bool _deepLinkHandled = false;

  @override
  void initState() {
    super.initState();
    loadStores();
    _setupPush();
    // مفضلة الحساب من السيرفر، من غير ما نعطّل فتح الرئيسية.
    unawaited(Favorites.instance.syncWithAccount());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// المتاجر المفتوحة من جدول `stores`، وأسماء أصنافها للبحث.
  Future<void> loadStores() async {
    if (mounted) setState(() => _error = null);
    try {
      final rows = await Api.instance.fetchStores();
      final names = await Api.instance.fetchMenuNames();
      final stores = [
        for (final row in rows)
          HomeStore.fromRow(row,
              productNames: names['${row['id']}'] ?? const <String>[]),
      ];
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _loading = false;
      });
      _openDeepLink();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = arabicError(e);
      });
    }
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
    if (_normalizeArabic(store.category).contains(normalizedQuery)) {
      return true;
    }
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
      MaterialPageRoute(builder: (_) => StoreScreen(store: store)),
    );
  }

  /// رابط المتجر من تطبيق التاجر: ?store=<id> بيفتح المتجر ده على طول.
  void _openDeepLink() {
    if (_deepLinkHandled) return;
    _deepLinkHandled = true;
    final id = Uri.base.queryParameters['store'];
    if (id == null || id.isEmpty) return;
    for (final store in _stores) {
      if (store.id == id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _openStore(store);
        });
        return;
      }
    }
  }

  void _openFavorites() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FavoritesScreen()),
    );
  }

  /// تسجيل إشعارات الطلبات مرة واحدة: بنطلب إذن المتصفح ونحفظ الاشتراك
  /// عشان العميل يعرف لما طلبه يتقبل أو يبقى في الطريق أو يوصل.
  Future<void> _setupPush() async {
    try {
      if (!Api.instance.isLoggedIn) return;
      final sub = await registerPushSubscription(Api.vapidPublicKey);
      if (sub == null) return;
      await Api.instance.savePushSubscription(sub);
    } catch (_) {
      // الإشعارات مش حرجة، لو فشلت مبنوقفش التطبيق.
    }
  }

  Future<void> _openProfile() async {
    if (!Api.instance.isLoggedIn) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AuthScreen()),
      );
      // بعد الدخول بنسجل إشعارات الطلبات للحساب الجديد.
      await _setupPush();
      if (!mounted) return;
      setState(() {});
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  void _openCart() {
    if (Cart.instance.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('السلة فاضية. اختار متجر وابدأ تطلب.')),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CartScreen()),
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
            _header(),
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

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Row(
        children: [
          const Text('🛵', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 8),
          const Text(
            'توصيلة',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFFFF6B00),
            ),
          ),
          const Spacer(),
          ListenableBuilder(
            listenable: Favorites.instance,
            builder: (context, _) {
              final hasFavorites = Favorites.instance.count > 0;
              return IconButton(
                onPressed: _openFavorites,
                tooltip: 'المفضلة',
                icon: Icon(
                  hasFavorites ? Icons.favorite : Icons.favorite_border,
                  color: hasFavorites ? const Color(0xFFFF6B00) : null,
                ),
              );
            },
          ),
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyOrdersScreen()),
            ),
            tooltip: 'طلباتي',
            icon: const Icon(Icons.receipt_long_outlined),
          ),
          IconButton(
            onPressed: _openProfile,
            tooltip: 'حسابي',
            icon: const Icon(Icons.person_outline),
          ),
          ListenableBuilder(
            listenable: Cart.instance,
            builder: (context, _) {
              final n = Cart.instance.count;
              return IconButton(
                onPressed: _openCart,
                tooltip: 'السلة',
                icon: Badge(
                  isLabelVisible: n > 0,
                  label: Text('$n'),
                  backgroundColor: const Color(0xFFFF6B00),
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return _errorView();
    }
    if (_stores.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.storefront, size: 72, color: Colors.grey),
              const SizedBox(height: 12),
              const Text('مفيش متاجر متاحة دلوقتي'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  setState(() => _loading = true);
                  loadStores();
                },
                child: const Text('جرب تاني'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: loadStores,
      child: _content(),
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off, size: 64, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              _error ?? 'مش عارفين نجيب المتاجر دلوقتي.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                loadStores();
              },
              child: const Text('جرب تاني'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    final isSearching = _search.trim().isNotEmpty;

    if (isSearching) {
      final results = _filteredStores;
      if (results.isEmpty) {
        return ListView(
          children: const [
            SizedBox(height: 120),
            Center(child: Text('مفيش نتائج')),
          ],
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: results.length,
        itemBuilder: (_, i) {
          final s = results[i];
          return StoreCardLarge(store: s, onTap: () => _openStore(s));
        },
      );
    }

    if (_selectedCategory != null) {
      final stores = _filteredStores;
      if (stores.isEmpty) {
        return ListView(
          children: const [
            SizedBox(height: 120),
            Center(child: Text('مفيش متاجر في التصنيف ده')),
          ],
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: stores.length,
        itemBuilder: (_, i) {
          final s = stores[i];
          return StoreCardLarge(store: s, onTap: () => _openStore(s));
        },
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // الأقسام اللي فيها متاجر بس. القسم الفاضي مكانه شريط التصنيفات
        // فوق، مش كارتين فاضيين في وسط الرئيسية.
        for (final cat in kCategories)
          if (_stores.any((s) => s.category == cat.key)) _buildSection(cat),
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
            itemCount: stores.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              if (i < stores.length) {
                final s = stores[i];
                return StoreCardSmall(store: s, onTap: () => _openStore(s));
              }
              return _SeeAllCard(
                onTap: () => setState(() => _selectedCategory = cat.key),
              );
            },
          ),
        ),
      ],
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
          border: Border.all(color: const Color(0xFFFF6B00), width: 1.2),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.chevron_left,
                color: Color(0xFFFF6B00), size: 26),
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
