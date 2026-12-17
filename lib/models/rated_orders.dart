import 'package:shared_preferences/shared_preferences.dart';

/// الطلبات اللي العميل قيّمها بالفعل.
///
/// بنحتفظ بيها على الجهاز عشان نافذة التقييم ما تسألوش تاني عن طلب قيّمه،
/// حتى لو التطبيق اتقفل واتفتح من جديد. السيرفر برضه بيرفض التقييم التاني،
/// فده مجرد توفير لسؤال مش محتاجينه.
class RatedOrders {
  RatedOrders._(this._key);

  /// تقييم المتجر.
  static final RatedOrders instance = RatedOrders._('rated_order_ids_v1');

  /// تقييم المندوب منفصل: العميل ممكن يقيّم المتجر ويسيب المندوب، والعكس.
  static final RatedOrders drivers =
      RatedOrders._('rated_driver_order_ids_v1');

  final String _key;

  /// آخر 200 تقييم بس؛ الأقدم مش محتاجينه ومش عايزين المفتاح يكبر.
  static const int _keep = 200;

  final Set<String> _ids = <String>{};
  bool _loaded = false;
  Future<void>? _loading;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _ids.addAll(prefs.getStringList(_key) ?? const <String>[]);
    } catch (_) {
      // لو التخزين مش متاح، بنكمل بالذاكرة بس.
    }
    _loaded = true;
    _loading = null;
  }

  bool contains(String orderId) => orderId.isNotEmpty && _ids.contains(orderId);

  Future<void> add(String orderId) async {
    if (orderId.isEmpty) return;
    await ensureLoaded();
    if (!_ids.add(orderId)) return;
    await _save();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _ids.toList();
      final trimmed =
          list.length > _keep ? list.sublist(list.length - _keep) : list;
      await prefs.setStringList(_key, trimmed);
    } catch (_) {
      // الفشل هنا مش مشكلة: الأسوأ إننا نسأل عن التقييم مرة كمان.
    }
  }
}
