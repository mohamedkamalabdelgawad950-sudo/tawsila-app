import 'dart:async';

import 'package:flutter/material.dart';
import '../api.dart';
import '../data/home_mock_data.dart';
import '../location.dart';
import '../models/cart.dart';
import '../models/favorites.dart';
import '../models/home_highlights.dart';
import '../models/home_store.dart';
import '../theme.dart';
import '../search.dart';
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

  /// فلاتر قائمة المتاجر: مفتوح دلوقتي، توصيل مجاني، وترتيب الأسرع.
  /// الفلاتر بتتطبق على التصفح والبحث الاتنين، وبيفضلوا شغالين لحد ما
  /// العميل يقفلهم بنفسه.
  bool _openNowOnly = false;
  bool _freeDeliveryOnly = false;
  bool _fastest = false;

  /// «الأقرب ليّا»: بنسأل الجهاز عن مكانه مرة واحدة، وبعدها بنرتب المتاجر
  /// بالمسافة. من غير إذن الموقع الفلتر مابيتفعّلش، وبنقول السبب.
  bool _nearest = false;
  bool _locating = false;
  double? _myLat;
  double? _myLng;

  /// نتيجة بحث السيرفر: معرّف المتجر -> عدد الأصناف المطابقة جواه،
  /// ومعاها النص اللي النتيجة دي بتاعته عشان منعرضش نتيجة قديمة.
  Map<String, int> _itemHits = const {};
  String _hitsFor = '';
  bool _searchBusy = false;
  Timer? _searchDebounce;
  int _searchSeq = 0;

  /// أقل عدد حروف نسأل السيرفر عنده. حرف واحد بيطابق أغلب الكتالوج (على
  /// الداتا الحقيقية: ٩ متاجر من ١٣)، وفهرس الـ trigram مش بيشتغل تحت ٣
  /// حروف، فالسؤال بيبقى مسح كامل للجدول مقابل نتيجة مش مفيدة. حرفين
  /// بيسيبوا أول حرف مكتوب من غير أي طلب، والباقي بيمشي على الفهرس.
  static const int _minServerQueryLength = 2;

  /// رسالة فشل البحث. null معناها إن آخر بحث نجح.
  String? _searchError;

  @override
  void initState() {
    super.initState();
    loadStores();
    _setupPush();
    // مفضلة الحساب من السيرفر، من غير ما نعطّل فتح الرئيسية.
    unawaited(Favorites.instance.syncWithAccount());
    // آخر متجر والأصناف الأكثر طلبًا من طلبات العميل.
    unawaited(HomeHighlights.instance.refresh());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// المتاجر المفتوحة من جدول `stores`.
  ///
  /// أسماء الأصناف مش بتنزل هنا خلاص: البحث بقى على السيرفر، فمفيش داعي
  /// ننزّل الكتالوج كله على الموبايل عشان نبحث فيه.
  Future<void> loadStores() async {
    if (mounted) setState(() => _error = null);
    try {
      final rows = await Api.instance.fetchStores();
      final stores = [
        for (final row in rows) HomeStore.fromRow(row),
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

  /// سحب لتحت: المتاجر + آخر متجر والأصناف الأكثر طلبًا.
  Future<void> _refreshAll() async {
    await Future.wait([
      loadStores(),
      HomeHighlights.instance.refresh(force: true),
    ]);
  }

  String _normalizeArabic(String input) => normalizeArabic(input);

  /// بحث واحد على السيرفر لكل نص، بعد ما العميل يبطّل يكتب بشوية.
  void _onSearchChanged(String value) {
    setState(() => _search = value);
    _searchDebounce?.cancel();
    final q = _normalizeArabic(value);
    if (q.length < _minServerQueryLength) {
      // قصير أوي على السيرفر: بنعرض اللي بيتطابق بالاسم أو التصنيف بس.
      setState(() {
        _itemHits = const {};
        _hitsFor = '';
        _searchBusy = false;
        _searchError = null;
      });
      return;
    }
    setState(() {
      _searchBusy = true;
      _searchError = null;
    });
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(_searchItems(q));
    });
  }

  Future<void> _searchItems(String query) async {
    final seq = ++_searchSeq;
    try {
      final hits = await Api.instance.searchMenuStores(query);
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _itemHits = hits;
        _hitsFor = query;
        _searchBusy = false;
        _searchError = null;
      });
    } catch (e) {
      // البحث فشل. لازم يبان فشل، مش «مفيش نتائج» — الاتنين قبل كده كانوا
      // مستحيل يختلفوا لأن البحث كان محلي ومش ممكن يفشل.
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _searchBusy = false;
        _searchError = arabicError(e);
      });
    }
  }

  bool _matchesSearch(HomeStore store, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (_normalizeArabic(store.name).contains(normalizedQuery)) return true;
    if (_normalizeArabic(store.category).contains(normalizedQuery)) {
      return true;
    }
    return _hitsFor == normalizedQuery && _itemHits.containsKey(store.id);
  }

  List<HomeStore> get _filteredStores {
    final q = _normalizeArabic(_search);
    final matched = _stores.where((s) {
      final matchSearch = _matchesSearch(s, q);
      final matchCat =
          _selectedCategory == null || s.category == _selectedCategory;
      return matchSearch && matchCat;
    }).toList();
    return _applyFilters(matched);
  }

  /// الفلاتر على أي قائمة متاجر بتتعرض، في التصفح أو في البحث.
  List<HomeStore> _applyFilters(List<HomeStore> stores) => filterStores(
        stores,
        openNowOnly: _openNowOnly,
        freeDeliveryOnly: _freeDeliveryOnly,
        fastest: _fastest,
        nearest: _nearest,
        nearLat: _myLat,
        nearLng: _myLng,
        minutesOfDay: minutesOfDayNow(),
      );

  bool get _hasFilters =>
      _openNowOnly || _freeDeliveryOnly || _fastest || _nearest;

  void _clearFilters() {
    setState(() {
      _openNowOnly = false;
      _freeDeliveryOnly = false;
      _fastest = false;
      _nearest = false;
    });
  }

  /// تشغيل/قفل «الأقرب». أول مرة بنسأل عن الموقع، ولو اتقفل مابنرجعش نسأل.
  Future<void> _toggleNearest() async {
    if (_nearest) {
      setState(() => _nearest = false);
      return;
    }
    if (_myLat != null && _myLng != null) {
      setState(() => _nearest = true);
      return;
    }
    setState(() => _locating = true);
    final res = await locateDevice();
    if (!mounted) return;
    setState(() => _locating = false);
    final pos = res.position;
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_locFailText(res.fail))),
      );
      return;
    }
    setState(() {
      _myLat = pos.latitude;
      _myLng = pos.longitude;
      _nearest = true;
    });
  }

  String _locFailText(LocFail? fail) {
    switch (fail) {
      case LocFail.serviceOff:
        return 'خدمة الموقع مقفولة في تليفونك. شغّلها وجرب تاني.';
      case LocFail.denied:
        return 'محتاجين إذن الموقع عشان نعرض أقرب المتاجر.';
      case LocFail.deniedForever:
        return 'إذن الموقع مرفوض من إعدادات المتصفح. افتحه من إعدادات الموقع وجرب تاني.';
      default:
        return 'مش عارفين نحدد مكانك دلوقتي. جرب تاني.';
    }
  }

  /// «الأسرع» بيظهر بس لما يكون فيه متجر واحد على الأقل محدد وقت توصيله،
  /// عشان ميبقاش فيه زرار مش بيعمل حاجة.
  bool get _canSortFastest => _stores.any((s) => s.hasDeliveryTime);

  Widget _filterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
          AppSpace.page, 0, AppSpace.page, AppSpace.x2),
      child: Row(
        children: [
          _filterChip(
            label: 'مفتوح دلوقتي',
            selected: _openNowOnly,
            onTap: () => setState(() => _openNowOnly = !_openNowOnly),
          ),
          const SizedBox(width: AppSpace.x2),
          _filterChip(
            label: 'توصيل مجاني',
            selected: _freeDeliveryOnly,
            onTap: () => setState(() => _freeDeliveryOnly = !_freeDeliveryOnly),
          ),
          const SizedBox(width: AppSpace.x2),
          _filterChip(
            label: 'الأقرب ليّا',
            selected: _nearest,
            busy: _locating,
            onTap: _toggleNearest,
          ),
          if (_canSortFastest) ...[
            const SizedBox(width: AppSpace.x2),
            _filterChip(
              label: 'الأسرع',
              selected: _fastest,
              onTap: () => setState(() => _fastest = !_fastest),
            ),
          ],
          if (_hasFilters) ...[
            const SizedBox(width: AppSpace.x1),
            TextButton(
              onPressed: _clearFilters,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryInk,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
              ),
              child: const Text('امسح الفلاتر'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool busy = false,
  }) {
    return FilterChip(
      avatar: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.primarySoft,
      side: BorderSide(color: selected ? AppColors.primary : AppColors.line),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        // نفس قاعدة التباين: البرتقالي الغامق هو اللي يتقرأ على الفاتح.
        color: selected ? AppColors.primaryInk : AppColors.text,
      ),
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  /// رسالة موحّدة لما الفلاتر تخلي القائمة فاضية.
  Widget _noFilterResults(String message) {
    return ListView(
      children: [
        const SizedBox(height: 100),
        Center(child: Text(message)),
        const SizedBox(height: AppSpace.x2),
        Center(
          child: TextButton(
            onPressed: _clearFilters,
            child: const Text('امسح الفلاتر'),
          ),
        ),
      ],
    );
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

    return Theme(
      data: buildAppTheme(),
      child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            SearchBarWidget(
              controller: _searchController,
              onChanged: _onSearchChanged,
            ),
            CategoryStrip(
              categories: kCategories,
              selectedKey: _selectedCategory,
              onSelect: (key) => setState(() {
                _selectedCategory = key.isEmpty ? null : key;
              }),
            ),
            _filterBar(),
            const Divider(height: 1),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    ));
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.x3, AppSpace.x1, 0),
      child: Row(
        children: [
          const Text('🛵', style: TextStyle(fontSize: 24)),
          const SizedBox(width: AppSpace.x2),
          const Text(
            'توصيلة',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
              height: 1.2,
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
      onRefresh: _refreshAll,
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

  /// فشل البحث: رسالة واضحة وزرار يعيد نفس البحث.
  Widget _searchErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              _searchError ?? 'مش عارفين ندوّر دلوقتي. اتأكد من النت وجرب تاني.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _retrySearch,
              child: const Text('جرب تاني'),
            ),
          ],
        ),
      ),
    );
  }

  void _retrySearch() {
    final q = _normalizeArabic(_searchController.text);
    if (q.length < _minServerQueryLength) return;
    setState(() {
      _searchError = null;
      _searchBusy = true;
    });
    unawaited(_searchItems(q));
  }

  Widget _content() {
    final isSearching = _search.trim().isNotEmpty;

    if (isSearching) {
      final results = _filteredStores;
      if (results.isEmpty) {
        if (_searchBusy) {
          // لسه بنسأل السيرفر: منقولش «مفيش نتائج» قبل ما نعرف.
          return const Center(child: CircularProgressIndicator());
        }
        if (_searchError != null) {
          return _searchErrorView();
        }
        if (_normalizeArabic(_search).length < _minServerQueryLength) {
          return ListView(
            children: const [
              SizedBox(height: 120),
              Center(
                child: Text('اكتب حرفين على الأقل عشان ندوّر في أصناف المتاجر.'),
              ),
            ],
          );
        }
        if (_hasFilters) return _noFilterResults('مفيش نتائج مطابقة للفلاتر');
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
        if (_hasFilters) return _noFilterResults('مفيش متاجر مطابقة للفلاتر');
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

    final visible = _applyFilters(_stores);
    if (visible.isEmpty && _hasFilters) {
      return _noFilterResults('مفيش متاجر مطابقة للفلاتر');
    }

    // «الأقرب ليّا» بيعرض قائمة واحدة مرتبة بالمسافة بدل الأقسام، لأن
    // الترتيب بالمسافة جوه كل قسم مش بيرتب المتاجر قدام العميل.
    if (_nearest && _myLat != null && _myLng != null) {
      return ListView.builder(
        padding: const EdgeInsets.all(AppSpace.page),
        itemCount: visible.length,
        itemBuilder: (_, i) {
          final s = visible[i];
          return StoreCardLarge(
            store: s,
            distanceKm: s.distanceKm,
            onTap: () => _openStore(s),
          );
        },
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // «اطلب تاني» و«اللي بتطلبه كتير» مش داخلين في الفلترة، فبينخفوا
        // لما يكون فيه فلتر شغال عشان ميعرضوش متجر العميل شايله.
        if (!_hasFilters)
          ListenableBuilder(
            listenable: HomeHighlights.instance,
            builder: (context, _) => _highlights(),
          ),
        // الأقسام اللي فيها متاجر بس. القسم الفاضي مكانه شريط التصنيفات
        // فوق، مش كارتين فاضيين في وسط الرئيسية.
        for (final cat in kCategories)
          if (visible.any((s) => s.category == cat.key))
            _buildSection(cat, visible),
      ],
    );
  }

  /// «آخر متجر» و«الأصناف اللي بتطلبها كتير» من طلبات العميل.
  /// ما بيظهرش حاجة لو مفيش حساب مربوط أو مفيش طلبات.
  Widget _highlights() {
    final highlights = HomeHighlights.instance;
    // قراءة بس: المسح وإعادة الجلب بيحصلوا من دورة حياة المصادقة.
    if (!highlights.hasAnything) return const SizedBox.shrink();

    final lastStore = highlights.lastStoreId == null
        ? null
        : _stores.where((s) => s.id == highlights.lastStoreId).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lastStore != null) _lastStoreCard(lastStore),
        if (highlights.topItems.isNotEmpty) ...[
          const SectionHeader(title: 'الأصناف اللي بتطلبها كتير'),
          SizedBox(
            height: 158,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: highlights.topItems.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _topItemCard(highlights.topItems[i]),
            ),
          ),
        ],
      ],
    );
  }

  Widget _lastStoreCard(HomeStore store) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openStore(store),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFFD3B0)),
              color: const Color(0xFFFFF9F4),
            ),
            child: Row(
              children: [
                Text(store.emoji, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('اطلب تاني من',
                          style: TextStyle(
                              fontSize: 12, color: Color(0xFF8A4B00))),
                      Text(store.name,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const Text('شوف المنيو',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFFF6B00),
                        fontWeight: FontWeight.w600)),
                const Icon(Icons.chevron_left, size: 18, color: Color(0xFFFF6B00)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topItemCard(TopOrderedItem item) {
    final store = _stores.where((s) => s.id == item.storeId).firstOrNull;
    return SizedBox(
      width: 132,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: store == null ? null : () => _openStore(store),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(13)),
                  child: SizedBox(
                    height: 64,
                    width: double.infinity,
                    child: (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                        ? Image.network(item.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                _itemPlaceholder(store?.emoji))
                        : _itemPlaceholder(store?.emoji),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text('طلبتها ${item.count} مرة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 10.5, color: Colors.black54)),
                      const SizedBox(height: 2),
                      // السعر بيظهر بس لو المنيو الحالي رجّعه لنفس المتجر.
                      if (item.price != null)
                        Text('${money(item.price!)} ج.م',
                            style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFFF6B00),
                                fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _itemPlaceholder(String? emoji) {
    return Container(
      color: const Color(0xFFFFF1E5),
      alignment: Alignment.center,
      child: Text(emoji ?? '🍽️', style: const TextStyle(fontSize: 26)),
    );
  }

  Widget _buildSection(HomeCategory cat, List<HomeStore> visible) {
    final stores = visible.where((s) => s.category == cat.key).toList();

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
