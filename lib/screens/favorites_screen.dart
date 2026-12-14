import 'package:flutter/material.dart';

import '../api.dart';
import '../models/favorites.dart';
import '../models/home_store.dart';
import '../theme.dart';
import 'store_screen.dart';

const Color _orange = Color(0xFFFF6B00);

/// المفضلة: المتاجر والأصناف اللي العميل حفظها.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// بنقرأ المحفوظ على الجهاز الأول، وبعدين نزامن مع الحساب لو الشبكة سامحة.
  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    await Favorites.instance.restore();
    await Favorites.instance.syncWithAccount();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  void _openStore(HomeStore store) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StoreScreen(store: store)),
    );
  }

  Future<void> _removeStore(FavoriteStore favorite) async {
    await Favorites.instance.removeStore(favorite.id);
    if (!mounted) return;
    _snack('اتشال من المفضلة');
  }

  Future<void> _removeProduct(FavoriteProduct favorite) async {
    await Favorites.instance.removeProduct(favorite.productId);
    if (!mounted) return;
    _snack('اتشال من المفضلة');
  }

  /// سطر صغير بيقول للعميل المفضلة محفوظة فين دلوقتي.
  String? get _localNote {
    if (!Api.instance.isLoggedIn) {
      return 'المفضلة محفوظة على الجهاز ده. سجل دخول عشان تفضل معاك على أي جهاز.';
    }
    if (Favorites.instance.localOnly) {
      return 'المفضلة محفوظة على الجهاز ده، وبتتزامن مع حسابك أول ما الاتصال بالسيرفر يشتغل.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المفضلة'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.text,
          labelColor: AppColors.text,
          unselectedLabelColor: AppColors.text.withValues(alpha: 0.85),
          tabs: const [
            Tab(text: 'المتاجر'),
            Tab(text: 'الأصناف'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: Favorites.instance,
              builder: (context, _) {
                final note = _localNote;
                return Column(
                  children: [
                    if (note != null) _localBanner(note),
                    Expanded(
                      child: TabBarView(
                        controller: _tabs,
                        children: [
                          _storesTab(),
                          _productsTab(),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _localBanner(String text) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFFFF7EF),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.primaryInk),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget _empty(String title, String body, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Colors.black26),
            const SizedBox(height: 12),
            Text(
              title,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _storesTab() {
    final stores = Favorites.instance.stores;
    if (stores.isEmpty) {
      return _empty(
        'لسه محفظتش متجر',
        'دوس على القلب في صفحة أي متجر، وهتلاقيه هنا.',
        Icons.storefront_outlined,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: stores.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final favorite = stores[i];
        final category = favorite.category;
        return _card(
          child: ListTile(
            onTap: () => _openStore(favorite.store),
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFFFF1E5),
              child: Text(
                favorite.emoji.isEmpty ? '🏬' : favorite.emoji,
                style: const TextStyle(fontSize: 20),
              ),
            ),
            title: Text(
              favorite.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              category.isEmpty
                  ? 'توصيل ${money(favorite.deliveryFee)} ج.م'
                  : '$category · توصيل ${money(favorite.deliveryFee)} ج.م',
            ),
            trailing: IconButton(
              tooltip: 'شيل من المفضلة',
              onPressed: () => _removeStore(favorite),
              icon: const Icon(Icons.favorite, color: AppColors.primaryInk),
            ),
          ),
        );
      },
    );
  }

  Widget _productsTab() {
    final products = Favorites.instance.products;
    if (products.isEmpty) {
      return _empty(
        'لسه محفظتش صنف',
        'دوس على القلب جنب أي صنف في منيو المتجر، وهتلاقيه هنا.',
        Icons.fastfood_outlined,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: products.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final favorite = products[i];
        final storeName = favorite.storeName;
        return _card(
          child: ListTile(
            onTap: () => _openStore(favorite.store),
            leading: _productImage(favorite),
            title: Text(
              favorite.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              storeName.isEmpty
                  ? '${money(favorite.price)} ج.م'
                  : '$storeName · ${money(favorite.price)} ج.م',
            ),
            trailing: IconButton(
              tooltip: 'شيل من المفضلة',
              onPressed: () => _removeProduct(favorite),
              icon: const Icon(Icons.favorite, color: AppColors.primaryInk),
            ),
          ),
        );
      },
    );
  }

  Widget _productImage(FavoriteProduct favorite) {
    if (favorite.imageUrl.isEmpty) {
      return Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0xFFFFF6EE),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.fastfood_outlined, color: AppColors.primaryInk),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        favorite.imageUrl,
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 46,
          height: 46,
          color: const Color(0xFFFFF6EE),
          child: const Icon(Icons.fastfood_outlined, color: AppColors.primaryInk),
        ),
      ),
    );
  }
}
