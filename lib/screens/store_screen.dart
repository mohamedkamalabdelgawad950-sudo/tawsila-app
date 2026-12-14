import 'package:flutter/material.dart';
import '../api.dart';
import '../models/cart.dart';
import '../models/favorites.dart';
import '../models/home_store.dart';
import '../maps.dart';
import '../models/menu_item.dart';
import '../theme.dart';
import '../search.dart';
import 'cart_screen.dart';
import 'widgets/rate_store_dialog.dart';
import 'widgets/search_bar_widget.dart';

class StoreScreen extends StatefulWidget {
  final HomeStore store;

  const StoreScreen({super.key, required this.store});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  List<MenuItem> _items = const [];
  bool _loading = true;
  String? _error;

  /// البحث جوه منيو المتجر (بالاسم، أثناء الكتابة).
  final TextEditingController _searchController = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    loadMenu();
    _maybeAskForRating();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// لو العميل عنده طلب متسلّم من المتجر ده ولسه ما قيّمهوش، بنسأله بعد ما الصفحة تفتح.
  Future<void> _maybeAskForRating() async {
    try {
      final pending = await Api.instance.pendingRating(widget.store.id);
      if (pending == null || !mounted) return;
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      await showRateStoreDialog(
        context,
        storeName: widget.store.name,
        orderNumber: '${pending['order_number'] ?? ''}',
        onSubmit: (stars, comment) =>
            Api.instance.rateOrder('${pending['id']}', stars, comment),
      );
    } catch (_) {
      // التقييم مش حرج، لو فشل مبنوقفش المتجر.
    }
  }

  /// المنيو المتاح من جدول `menu_items` للمتجر ده.
  /// [force] بيتنادى من السحب للتحديث: بيتخطى الكاش ويجيب كل حاجة من جديد.
  Future<void> loadMenu({bool force = false}) async {
    if (mounted) setState(() => _error = null);
    try {
      final rows =
          await Api.instance.fetchMenu(widget.store.id, force: force);
      final items = [for (final row in rows) MenuItem.fromRow(row)];
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = arabicError(e);
      });
    }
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

  Future<void> _add(MenuItem item) async {
    final cart = Cart.instance;
    if (!cart.isSameStore(widget.store.id)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('السلة فيها حاجة من متجر تاني'),
          content: Text(
              'لو ضفت من ${widget.store.name} السلة القديمة هتتمسح. تحب نكمل؟'),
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
      cart.clear();
    }
    if (cart.storeId == null) {
      cart.startStore(
        widget.store.id,
        widget.store.name,
        widget.store.deliveryFee,
        lat: widget.store.latitude,
        lng: widget.store.longitude,
      );
    }
    var variant = item.variants.isEmpty ? null : item.variants.first.name;
    var addons = <String>[];
    var price = item.price;
    if (item.hasOptions) {
      final picked = await _pickOptions(item);
      if (picked == null) return;
      variant = picked.$1;
      addons = picked.$2;
      price = picked.$3;
    }
    cart.add(item.name, price, id: item.id, variant: variant, addons: addons);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('اتضاف: ${item.name}'),
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  void _openCart() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CartScreen()),
    );
  }

  /// حفظ المتجر أو شيله من المفضلة.
  Future<void> _toggleStoreFavorite() async {
    final saved = await Favorites.instance.toggleStore(widget.store);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'المتجر اتضاف للمفضلة' : 'المتجر اتشال من المفضلة'),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  /// حفظ الصنف أو شيله من المفضلة.
  Future<void> _toggleItemFavorite(MenuItem item) async {
    if (item.id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مقدرناش نحفظ الصنف ده دلوقتي.')),
      );
      return;
    }
    final saved = await Favorites.instance.toggleProduct(widget.store, item);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'الصنف اتضاف للمفضلة' : 'الصنف اتشال من المفضلة'),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildAppTheme(),
      child: Scaffold(
      appBar: AppBar(
        title: Text(widget.store.name),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
        actions: [
          ListenableBuilder(
            listenable: Favorites.instance,
            builder: (context, _) {
              final saved = Favorites.instance.isStoreSaved(widget.store.id);
              return IconButton(
                onPressed: _toggleStoreFavorite,
                tooltip: saved ? 'شيل من المفضلة' : 'أضف للمفضلة',
                icon: Icon(saved ? Icons.favorite : Icons.favorite_border),
              );
            },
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
                  backgroundColor: Colors.white,
                  textColor: AppColors.primaryInk,
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // خانة البحث بتظهر بس لما المنيو يكون جاهز.
          if (!_loading && _error == null && _items.isNotEmpty)
            SearchBarWidget(
              controller: _searchController,
              onChanged: (value) => setState(() => _search = value),
              hintText: 'ابحث في منيو المتجر...',
            ),
          Expanded(child: _buildBody()),
        ],
      ),
      bottomNavigationBar: _cartBar(),
    ));
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.wifi_off, size: 64, color: Colors.grey),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  setState(() => _loading = true);
                  loadMenu();
                },
                child: const Text('جرب تاني'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.storefront, size: 80, color: AppColors.primaryInk),
            const SizedBox(height: 16),
            Text(
              widget.store.name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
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

    final query = _search.trim();
    if (query.isNotEmpty) {
      final results = filterMenuByName(_items, query);
      if (results.isEmpty) {
        return ListView(
          children: const [
            SizedBox(height: 120),
            Center(child: Text('مفيش نتائج')),
          ],
        );
      }
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _categoryHeader('نتائج البحث', results.length),
          for (final item in results) _menuItemCard(item),
        ],
      );
    }

    final groups = _groupedItems;

    return RefreshIndicator(
      onRefresh: () => loadMenu(force: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _storeLocationBar(),
          for (final group in groups) ...[
            _categoryHeader(group.key, group.value.length),
            for (final item in group.value) _menuItemCard(item),
          ],
        ],
      ),
    );
  }

  /// موقع المتجر على الخريطة، وبيظهر بس لما المتجر محدد مكانه.
  Widget _storeLocationBar() {
    final store = widget.store;
    if (!store.hasLocation) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.page, AppSpace.x2, AppSpace.page, 0),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () async {
            final opened = await openInMaps(
              lat: store.latitude,
              lng: store.longitude,
              query: store.name,
            );
            if (!opened && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('مش قادرين نفتح تطبيق الخرائط.')),
              );
            }
          },
          icon: const Icon(Icons.map_outlined, size: 18),
          label: const Text('افتح في خرائط جوجل — موقع المتجر'),
        ),
      ),
    );
  }

  Widget _cartBar() {
    return ListenableBuilder(
      listenable: Cart.instance,
      builder: (context, _) {
        final cart = Cart.instance;
        if (cart.isEmpty) return const SizedBox.shrink();
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.fromLTRB(
              AppSpace.page, AppSpace.x2, AppSpace.page, AppSpace.x3),
            padding: const EdgeInsets.all(AppSpace.x4),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: AppElevation.bar,
            ),
            child: FilledButton(
              onPressed: _openCart,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.shopping_cart, size: 20),
                  const SizedBox(width: 8),
                  Text('عرض السلة (${cart.count})'),
                  const SizedBox(width: 10),
                  Text('${money(cart.total)} ج.م',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _categoryHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page, AppSpace.sectionGap, AppSpace.page, AppSpace.x3),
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
          Text(title, style: AppText.sectionTitle),
          const SizedBox(width: AppSpace.x2),
          Text('$count صنف', style: AppText.caption.copyWith(fontSize: 11)),
        ],
      ),
    );
  }

  Widget _itemImage(MenuItem item) {
    final url = item.imageUrl;
    if (url.isEmpty) {
      return Container(
        width: 88,
        height: 88,
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(AppRadius.inner),
        ),
        // مكان الصورة فاضي: رمادي محايد مش برتقالي، لأن ده مش عنصر براند
        // والبرتقالي عليه كان ٢.٥٨:١ على الخوخي (تحت ٣:١)، والرمادي ٤.٣٧:١.
        child: const Icon(Icons.fastfood_outlined,
            size: 32, color: AppColors.textMuted),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.inner),
      child: Image.network(
        url,
        width: 88,
        height: 88,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 88,
          height: 88,
          color: AppColors.primarySoft,
          child: const Icon(Icons.fastfood_outlined,
              size: 32, color: AppColors.textMuted),
        ),
      ),
    );
  }

  /// قلب صغير جنب اسم الصنف، بيفضله أو بيشيله من المفضلة.
  Widget _favoriteButton(MenuItem item) {
    return ListenableBuilder(
      listenable: Favorites.instance,
      builder: (context, _) {
        final saved = Favorites.instance.isProductSaved(item.id);
        return IconButton(
          onPressed: () => _toggleItemFavorite(item),
          tooltip: saved ? 'شيل من المفضلة' : 'أضف للمفضلة',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(
            saved ? Icons.favorite : Icons.favorite_border,
            size: 20,
            color: saved ? _orange : Colors.grey.shade400,
          ),
        );
      },
    );
  }

  Widget _menuItemCard(MenuItem item) {
    final enabled = item.available;
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpace.page, 0, AppSpace.page, AppSpace.cardGap),
      padding: const EdgeInsets.all(AppSpace.x3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: AppElevation.cardBorder,
        boxShadow: AppElevation.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _itemImage(item),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.itemTitle.copyWith(
                              color:
                                  enabled ? AppColors.text : AppColors.textMuted,
                            ),
                          ),
                        ),
                        _favoriteButton(item),
                      ],
                    ),
                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.description,
                        style: AppText.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
            ],
          ),
          const SizedBox(height: AppSpace.x2),
          Row(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    money(item.price),
                    style: AppText.price.copyWith(
                      fontSize: 16,
                      color: enabled ? AppColors.text : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text('ج.م', style: AppText.priceUnit),
                ],
              ),
              const Spacer(),
              _qtyControl(item),
            ],
          ),
        ],
      ),
    );
  }

  /// نافذة اختيار الحجم والإضافات. بترجّع (الحجم، الإضافات، سعر الوحدة)
  /// أو null لو العميل قفلها.
  Future<(String?, List<String>, double)?> _pickOptions(MenuItem item) {
    String? variant = item.variants.isEmpty ? null : item.variants.first.name;
    final chosen = <String>{};
    return showModalBottomSheet<(String?, List<String>, double)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          double unit() => item.unitPrice(
                variant: variant,
                addons: chosen.toList(),
              );
          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(item.name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
                if (item.variants.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('اختار الحجم',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final v in item.variants)
                        ChoiceChip(
                          label: Text('${v.name} · ${money(v.price)} ج.م'),
                          selected: variant == v.name,
                          selectedColor: const Color(0xFFFFF1E5),
                          onSelected: (_) => setSheet(() => variant = v.name),
                        ),
                    ],
                  ),
                ],
                if (item.addons.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('إضافات',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in item.addons)
                        FilterChip(
                          label: Text('${a.name} +${money(a.price)}'),
                          selected: chosen.contains(a.name),
                          selectedColor: const Color(0xFFFFF1E5),
                          onSelected: (on) => setSheet(() {
                            if (on) {
                              chosen.add(a.name);
                            } else {
                              chosen.remove(a.name);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _orange,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.pop(
                      ctx, (variant, chosen.toList(), unit())),
                  child: Text('أضف للسلة · ${money(unit())} ج.م'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _qtyControl(MenuItem item) {
    return ListenableBuilder(
      listenable: Cart.instance,
      builder: (context, _) {
        final qty = Cart.instance.qtyOf(item.name);
        // الأصناف اللي ليها أحجام أو إضافات بتتزود من نافذة الاختيارات،
        // عشان زرار الناقص ميشيلش من سطر غير اللي العميل شافه.
        if (qty == 0 || item.hasOptions) {
          return SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: () => _add(item),
              style: FilledButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: AppColors.text,
                minimumSize: const Size(64, 48),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                textStyle: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700),
              ),
              child: const Text('أضف'),
            ),
          );
        }
        return Container(
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1E5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: EdgeInsets.zero,
                onPressed: () {
                  final line = Cart.instance.lines
                      .where((l) => l.name == item.name)
                      .lastOrNull;
                  if (line != null) {
                    Cart.instance.setQty(line.key, line.qty - 1);
                  }
                },
                icon: const Icon(Icons.remove, size: 18, color: AppColors.primaryInk),
              ),
              Text('$qty',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14)),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: EdgeInsets.zero,
                onPressed: () => _add(item),
                icon: const Icon(Icons.add, size: 18, color: AppColors.primaryInk),
              ),
            ],
          ),
        );
      },
    );
  }
}
