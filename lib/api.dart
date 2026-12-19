import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_google.dart';
import 'first_order.dart';
import 'models/order_chat.dart';
import 'models/rated_orders.dart';

/// خطأ جاي من السيرفر أو من الشبكة، مع رسالة عربية جاهزة للعرض.
class ApiException implements Exception {
  final String message;
  final int? status;
  final String code;
  ApiException(this.message, {this.status, this.code = ''});

  @override
  String toString() => message;
}

/// رسالة عربية مفهومة لأي خطأ.
String arabicError(Object error) {
  if (error is ApiException) {
    final msg = error.message;
    final low = msg.toLowerCase();
    if (error.code == 'not_authenticated' || error.code == 'session_expired') {
      return 'لازم تسجل دخول تاني عشان تكمل الطلب.';
    }
    if (error.code == 'timeout') {
      return 'النت بطيء والسيرفر مش رد. جرب تاني بعد شوية.';
    }
    if (error.code == 'confirm_email') {
      return msg;
    }
    if (error.code == 'invalid_credentials' ||
        low.contains('invalid login credentials') ||
        low.contains('invalid grant')) {
      return 'البريد أو كلمة السر غلط.';
    }
    if (error.code == 'user_already_exists' || error.status == 422) {
      return 'فيه حساب بالبريد ده بالفعل. جرّب تسجيل الدخول.';
    }
    if (error.code == 'email_not_confirmed') {
      return 'الحساب محتاج تأكيد الإيميل.';
    }
    if (msg.startsWith('item_not_available')) {
      final name = msg.split(':').length > 1 ? msg.split(':')[1] : '';
      return name.isEmpty
          ? 'فيه صنف في السلة بقى غير متاح. راجع السلة وجرب تاني.'
          : 'الصنف "$name" بقى غير متاح. شيله من السلة وجرب تاني.';
    }
    switch (msg) {
      case 'address_too_short':
        return 'اكتب عنوان واضح: الشارع والمنطقة ورقم العمارة.';
      case 'bad_payment_method':
        return 'طريقة الدفع مش مدعومة.';
      case 'empty_cart':
        return 'السلة فاضية.';
      case 'bad_quantity':
        return 'الكمية غلط. راجع السلة.';
      case 'store_not_found':
        return 'المتجر مش متاح دلوقتي.';
      case 'profile_missing':
        return 'الحساب ده ملوش بروفايل، مش هينفع نكمل بيه.';
      case 'not_your_order':
        return 'الطلب ده مش بتاع الحساب ده.';
      case 'order_has_no_store':
      case 'order_has_no_items':
        return 'مش لاقيين أصناف الطلب ده. اطلب من المتجر مباشرة.';
      case 'order_not_found':
        return 'مش لاقيين الطلب ده.';
      case 'email_not_verified':
        return 'لازم تأكد بريدك الأول. افتح الرسالة اللي بعتناها واضغط اللينك، '
            'وبعدين جرب تاني.';
      case 'not_authenticated':
        return 'لازم تسجل دخول تاني عشان تكمل الطلب.';
    }
    return 'حصلت مشكلة مؤقتة. جرب تاني بعد شوية.';
  }
  return 'مفيش اتصال بالسيرفر. اتأكد من النت وجرب تاني.';
}

class Session {
  final String accessToken;
  final String refreshToken;
  final int expiresAt; // epoch seconds
  final String userId;
  final String email;

  /// جلسة فايربيز: التوكن هو ID token من فايربيز، وبيتجدد من SDK في
  /// المتصفح لأن نسخة الويب مش بتدّي refresh token.
  final bool firebase;

  const Session({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
    this.firebase = false,
  });

  bool get expiresSoon =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 >= expiresAt - 30;

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt,
        'user_id': userId,
        'email': email,
        'firebase': firebase,
      };

  factory Session.fromJson(Map<String, dynamic> j) => Session(
        accessToken: '${j['access_token'] ?? ''}',
        refreshToken: '${j['refresh_token'] ?? ''}',
        expiresAt: (j['expires_at'] as num?)?.toInt() ?? 0,
        userId: '${j['user_id'] ?? ''}',
        email: '${j['email'] ?? ''}',
        firebase: j['firebase'] == true,
      );
}

class Profile {
  final String id;
  final String role;
  final String phone;
  final String fullName;

  const Profile({
    required this.id,
    required this.role,
    required this.phone,
    required this.fullName,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'phone': phone,
        'full_name': fullName,
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: '${j['id'] ?? ''}',
        role: '${j['role'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        fullName: '${j['full_name'] ?? ''}',
      );
}

/// صفحة من طلبات العميل.
class OrdersPage {
  final List<Map<String, dynamic>> rows;

  /// فيه طلبات أقدم من اللي في الصفحة دي.
  final bool hasMore;

  /// مؤشر الصفحة اللي بعدها (آخر طلب في الصفحة دي)، أو null لو مفيش مؤشر صالح.
  final String? nextCursor;

  const OrdersPage({
    required this.rows,
    required this.hasMore,
    this.nextCursor,
  });

  static const OrdersPage empty =
      OrdersPage(rows: [], hasMore: false, nextCursor: null);
}

/// كل التعامل مع Supabase (المشروع uxgwwgxozrrivaoyrsuq) من مكان واحد.
///
/// الأسعار والطلب نفسه بيتعملوا بدالة `place_order` على الداتابيز، فهي اللي
/// بتقرأ أسعار المنيو الحقيقية وبتحدد الإجمالي ورقم الطلب. التطبيق بيبعت
/// أسماء الأصناف والكميات بس.
class Api {
  Api._();
  static final Api instance = Api._();

  static const String base = 'https://uxgwwgxozrrivaoyrsuq.supabase.co';

  /// المفتاح العام (anon) بتاع المشروع. مش مفتاح إداري.
  static const String anonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InV4Z3d3Z3hvenJyaXZhb3lyc3VxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTcwMDI2NjcsImV4cCI6MjExMjU3ODY2N30._pUHkE9cNoJdoEIgMgGsn1oke2hqzlIClL5n9UV7l1w';

  static const String _sessionKey = 'td_session';
  static const String _profileKey = 'td_profile';

  /// لو السيرفر أو الشبكة وقفوا، بنوقف بعد المدة دي وبنقول للعميل إن النت
  /// بطيء، بدل ما الشاشة تفضل على اللودر للأبد.
  static const Duration _timeout = Duration(seconds: 25);

  Session? _sessionValue;

  /// الجلسة. أي تغيير فيها (دخول، خروج، تبديل حساب) بيتبلّغ للمستمعين.
  Session? get _session => _sessionValue;

  /// نفس الجلسة، للقراءة من برة الملف (تجديد التوكن بعد تأكيد البريد).
  Session? get session => _sessionValue;

  set _session(Session? value) {
    final before = _sessionValue?.userId;
    _sessionValue = value;
    final after = value?.userId;
    if (before == after) return;
    for (final listener in List.of(_accountListeners)) {
      try {
        listener(after);
      } catch (_) {
        // مستمع غلط ما يوقفش تسجيل الدخول.
      }
    }
  }

  final List<void Function(String? accountId)> _accountListeners = [];

  /// بيتنادى لما الحساب النشط يتغير: تسجيل دخول، خروج، أو تبديل حساب.
  /// بيرجّع معرّف الحساب الجديد (null = مفيش حساب).
  void addAccountListener(void Function(String? accountId) listener) {
    if (!_accountListeners.contains(listener)) _accountListeners.add(listener);
  }

  void removeAccountListener(void Function(String? accountId) listener) {
    _accountListeners.remove(listener);
  }

  Profile? _profile;

  bool get isLoggedIn => _session != null;
  Profile? get profile => _profile;
  String? get userId => _session?.userId;
  String? get email => _session?.email;

  // ---------- HTTP ----------
  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool auth = false,
    Map<String, String>? extraHeaders,
  }) async {
    if (auth) await _refreshIfNeeded();
    final uri = Uri.parse('$base$path').replace(queryParameters: query);
    final headers = <String, String>{
      'apikey': anonKey,
      'Content-Type': 'application/json',
      if (auth && _session != null)
        'Authorization': 'Bearer ${_session!.accessToken}',
      if (extraHeaders != null) ...extraHeaders,
    };
    final payload = body == null ? null : jsonEncode(body);
    late http.Response res;
    try {
      switch (method) {
        case 'GET':
          res = await http.get(uri, headers: headers).timeout(_timeout);
          break;
        case 'POST':
          res = await http
              .post(uri, headers: headers, body: payload)
              .timeout(_timeout);
          break;
        case 'PATCH':
          res = await http
              .patch(uri, headers: headers, body: payload)
              .timeout(_timeout);
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: headers).timeout(_timeout);
          break;
        default:
          throw ArgumentError('method $method');
      }
    } on TimeoutException {
      throw ApiException('timeout', code: 'timeout');
    }
    return _decode(res);
  }

  dynamic _decode(http.Response res) {
    final text = utf8.decode(res.bodyBytes);
    dynamic body;
    if (text.isNotEmpty) {
      try {
        body = jsonDecode(text);
      } catch (_) {
        body = text;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    var message = 'http ${res.statusCode}';
    var code = '';
    if (body is Map) {
      message = '${body['msg'] ?? body['message'] ?? body['error_description'] ?? body['error'] ?? message}';
      code = '${body['error_code'] ?? body['code'] ?? body['error'] ?? ''}';
      if (code == '42501' || code == 'PGRST202') code = '';
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      if (code.isEmpty) code = 'not_authenticated';
    }
    throw ApiException(message, status: res.statusCode, code: code);
  }

  // ---------- SESSION ----------
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null) return;
    try {
      _session = Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final p = prefs.getString(_profileKey);
      if (p != null) {
        _profile = Profile.fromJson(jsonDecode(p) as Map<String, dynamic>);
      }
    } catch (_) {
      _session = null;
      _profile = null;
    }
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (_session == null) {
      await prefs.remove(_sessionKey);
      await prefs.remove(_profileKey);
      return;
    }
    await prefs.setString(_sessionKey, jsonEncode(_session!.toJson()));
    if (_profile != null) {
      await prefs.setString(_profileKey, jsonEncode(_profile!.toJson()));
    }
  }

  Future<void> _storeSession(dynamic data) async {
    if (data is! Map || data['access_token'] == null) {
      throw ApiException('اتعمل الحساب. أكّد الإيميل الأول وبعدين ادخل.',
          code: 'confirm_email');
    }
    final user = data['user'] as Map?;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
    _session = Session(
      accessToken: '${data['access_token']}',
      refreshToken: '${data['refresh_token'] ?? ''}',
      expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + expiresIn - 60,
      userId: '${user?['id'] ?? ''}',
      email: '${user?['email'] ?? ''}',
    );
    await _saveSession();
  }

  Future<void> _refreshIfNeeded() async {
    final s = _session;
    if (s == null) return;
    if (!s.expiresSoon) return;
    if (s.firebase) {
      // جلسة فايربيز: مفيش refresh token، فبنسأل SDK في المتصفح عن توكن
      // جديد. لو رجع فاضي دي جلسة خلصت — بنخرج ومش بنعمل لوب إعادة محاولة.
      final fresh = await googleIdToken();
      if (fresh.isEmpty) {
        await signOut();
        throw ApiException(
            'الدخول بجوجل مش شغال دلوقتي. جرّب تاني بعد شوية، أو كمّل بالإيميل وكلمة السر.',
            code: 'session_expired');
      }
      _session = Session(
        accessToken: fresh,
        refreshToken: '',
        expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600 - 60,
        userId: s.userId,
        email: s.email,
        firebase: true,
      );
      await _saveSession();
      return;
    }
    if (s.refreshToken.isEmpty) {
      await signOut();
      throw ApiException('session_expired', code: 'session_expired');
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final data = await _send('POST', '/auth/v1/token',
            query: {'grant_type': 'refresh_token'},
            body: {'refresh_token': s.refreshToken});
        await _storeSession(data);
        return;
      } on ApiException catch (e) {
        // الشبكة قطعت أو السيرفر وقع: بنجرب تاني من غير ما نطرد العميل برة.
        final retryable = e.code == 'timeout' ||
            (e.status != null && e.status! >= 500);
        if (retryable && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 700));
          continue;
        }
        if (retryable) throw e;
        await signOut();
        throw ApiException('session_expired', code: 'session_expired');
      }
    }
  }

  Future<void> signIn(String email, String password) async {
    final data = await _send('POST', '/auth/v1/token',
        query: {'grant_type': 'password'},
        body: {'email': email, 'password': password});
    await _storeSession(data);
    await loadProfile();
  }

  Future<void> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final data = await _send('POST', '/auth/v1/signup', body: {
      'email': email,
      'password': password,
      'data': {'full_name': name, 'phone': phone},
    });
    await _storeSession(data);
    await loadProfile();
  }

  Future<void> signOut() async {
    _session = null;
    _profile = null;
    await _saveSession();
  }

  /// بيمسح البروفايل المخزّن (ذاكرة + قرص). بيتنادى لما الجلسة تتغير عشان
  /// ما تظهرش بيانات حساب سابق لحد ما بروفايل الحساب الحالي يتحمّل.
  Future<void> clearCachedProfile() async {
    _profile = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profileKey);
  }

  Future<Profile> loadProfile() async {
    final uid = userId;
    if (uid == null) throw ApiException('not_authenticated', code: 'not_authenticated');
    final rows = await _send('GET', '/rest/v1/profiles',
        query: {
          'select': 'id,role,phone,full_name',
          'id': 'eq.$uid',
        },
        auth: true) as List;
    if (rows.isEmpty) {
      await signOut();
      throw ApiException('profile_missing', code: 'profile_missing');
    }
    _profile = Profile.fromJson(rows.first as Map<String, dynamic>);
    await _saveSession();
    return _profile!;
  }

  /// تعديل الاسم والموبايل مع بعض من شاشة "حسابي".
  Future<Profile> saveProfile({String? fullName, String? phone}) async {
    final uid = userId;
    if (uid == null) {
      throw ApiException('not_authenticated', code: 'not_authenticated');
    }
    final current = _profile;
    final patch = <String, dynamic>{};
    if (fullName != null) patch['full_name'] = fullName;
    if (phone != null) patch['phone'] = phone;
    if (patch.isEmpty && current != null) return current;
    await _send('PATCH', '/rest/v1/profiles',
        query: {'id': 'eq.$uid'}, body: patch, auth: true);
    _profile = Profile(
      id: current?.id ?? uid,
      role: current?.role ?? 'customer',
      phone: phone ?? current?.phone ?? '',
      fullName: fullName ?? current?.fullName ?? '',
    );
    await _saveSession();
    return _profile!;
  }

  Future<void> savePhone(String phone) async {
    final uid = userId;
    if (uid == null) throw ApiException('not_authenticated', code: 'not_authenticated');
    await _send('PATCH', '/rest/v1/profiles',
        query: {'id': 'eq.$uid'}, body: {'phone': phone}, auth: true);
    _profile = Profile(
      id: _profile?.id ?? uid,
      role: _profile?.role ?? 'customer',
      phone: phone,
      fullName: _profile?.fullName ?? '',
    );
    await _saveSession();
  }

  // ---------- DATA ----------
  Future<List<Map<String, dynamic>>> fetchStores() async {
    final rows = await _send('GET', '/rest/v1/stores', query: {
      'select':
          'id,name,category,emoji,delivery_fee,rating,delivery_min_minutes,'
          'delivery_max_minutes,latitude,longitude,open_time,close_time,'
          'auto_hours',
      'active': 'eq.true',
      'order': 'name.asc',
    }) as List;
    return rows.cast<Map<String, dynamic>>();
  }

  /// بحث أسماء الأصناف على السيرفر: بيرجع كل متجر فيه صنف متاح مطابق،
  /// وعدد الأصناف المطابقة جواه.
  ///
  /// طلب واحد لكل بحث، بدل ما التطبيق ينزّل كتالوج الأصناف كله (١٢٠ ألف
  /// صنف في ١٢١ صفحة) على الموبايل عشان يبحث فيه محليًا.
  Future<Map<String, int>> searchMenuStores(String query) async {
    final rows = await _send('POST', '/rest/v1/rpc/search_menu_items',
        body: {'p_query': query}, auth: true) as List;
    final out = <String, int>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final id = '${row['store_id'] ?? ''}';
      if (id.isEmpty) continue;
      out[id] = (row['matches'] as num?)?.toInt() ?? 1;
    }
    return out;
  }

  /// كاش قصير للمنيو: فتح المتجر تاني مش بيعمل نفس الطلبات من الأول.
  static final Map<String, ({DateTime at, List<Map<String, dynamic>> items})>
      _menuCache = {};
  static const Duration _menuCacheTtl = Duration(minutes: 3);

  Future<List<Map<String, dynamic>>> fetchMenu(String storeId,
      {bool force = false}) async {
    final hit = _menuCache[storeId];
    if (!force &&
        hit != null &&
        DateTime.now().difference(hit.at) < _menuCacheTtl) {
      // كاش: مش بنعيد الأربع طلبات، بس بنسأل عن الحاجة اللي بتتغير
      // (السعر والمتوفر) عشان صنف خلص أو سعر اتغير ميبقاش قديم قدام العميل.
      final refreshed = await _revalidateMenu(storeId, hit.items);
      // بنسيب وقت التحميل الكامل زي ما هو: لو جددناه هنا، العميل اللي بيفتح
      // المتجر كل شوية الكاش ما بيفضاشش أبدًا، وحاجات مش بتتحدث في التحديث
      // الخفيف (أسعار الأحجام والإضافات) تفضل قديمة من غير حد.
      _menuCache[storeId] = (at: hit.at, items: refreshed);
      return refreshed;
    }
    final items = await _fetchMenuFromServer(storeId);
    _menuCache[storeId] = (at: DateTime.now(), items: items);
    return items;
  }

  /// تحديث خفيف للمنيو المكاش: طلب واحد صغير بدل أربعة.
  ///
  /// بيشيل الأصناف اللي خلصت، بيحدّث السعر، ولو ظهر صنف جديد بيخرج الكاش
  /// كله عشان التحميل الجاي يكون كامل.
  Future<List<Map<String, dynamic>>> _revalidateMenu(
      String storeId, List<Map<String, dynamic>> cached) async {
    try {
      final rows = await _send('GET', '/rest/v1/menu_items', query: {
        'select': 'id,price,available',
        'store_id': 'eq.$storeId',
        'order': 'created_at.asc',
      }) as List;
      final live = <String, Map<String, dynamic>>{};
      for (final row in rows) {
        if (row is! Map) continue;
        live['${row['id'] ?? ''}'] = Map<String, dynamic>.from(row);
      }
      final kept = <Map<String, dynamic>>[];
      for (final item in cached) {
        final row = live['${item['id'] ?? ''}'];
        if (row == null) continue; // الصنف اتشال من المنيو
        if (row['available'] != true) continue; // خلص دلوقتي
        final price = (row['price'] as num?)?.toDouble();
        if (price != null) item['price'] = price;
        kept.add(item);
      }
      final known = cached.map((e) => '${e['id'] ?? ''}').toSet();
      final appeared = live.entries.any(
          (e) => !known.contains(e.key) && e.value['available'] == true);
      if (appeared) _menuCache.remove(storeId);
      return kept;
    } catch (_) {
      // لو التحديث الخفيف فشل، بنعرض الكاش زي ما هو بدل ما نعطّل المتجر.
      return cached;
    }
  }

  /// بيتنادى بعد أي تعديل في المنيو من صاحب المتجر أو لما نطلب تحديث.
  static void clearMenuCache([String? storeId]) {
    if (storeId == null) {
      _menuCache.clear();
    } else {
      _menuCache.remove(storeId);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchMenuFromServer(String storeId) async {
    final rows = await _send('GET', '/rest/v1/menu_items', query: {
      'select': 'id,name,description,price,category,available,image_url',
      'store_id': 'eq.$storeId',
      'available': 'eq.true',
      'order': 'created_at.asc',
    }) as List;
    final items = [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    if (items.isEmpty) return items;
    // الأحجام والإضافات: بنقراها من جداولها وبنحطها جوه كل صنف.
    // أي حاجة مش موجودة في الداتابيز مش هتتعرض للعميل، فمش هيتبعت
    // للسيرفر اسم مش معروف.
    final variants = <String, List<Map<String, dynamic>>>{};
    final addons = <String, List<Map<String, dynamic>>>{};
    for (final table in ['menu_item_variants', 'menu_item_addons']) {
      final target = table == 'menu_item_variants' ? variants : addons;
      try {
        final opts = await _send('GET', '/rest/v1/$table', query: {
          'select': 'id,item_id,name,price,sort_order',
          'store_id': 'eq.$storeId',
          'order': 'sort_order.asc,name.asc',
        }, auth: true) as List;
        for (final row in opts) {
          if (row is! Map) continue;
          final itemId = '${row['item_id'] ?? ''}';
          if (itemId.isEmpty) continue;
          target.putIfAbsent(itemId, () => <Map<String, dynamic>>[]).add(
                Map<String, dynamic>.from(row),
              );
        }
      } catch (_) {
        // لو الجدول مش متاح، المنيو بيفضل زي ما هو من غير اختيارات.
      }
    }
    for (final item in items) {
      final id = '${item['id'] ?? ''}';
      item['variants'] = variants[id] ?? const [];
      item['addons'] = addons[id] ?? const [];
    }
    return items;
  }

  /// متجر واحد بمعرّفه، حتى لو مش ظاهر في الرئيسية (متجر قفل مثلًا).
  /// بيرجع null لو المتجر مش موجود.
  Future<Map<String, dynamic>?> fetchStore(String storeId) async {
    final data = await _send('GET', '/rest/v1/stores', query: {
      'select': '$_storeColumns,active',
      'id': 'eq.$storeId',
      'limit': '1',
    });
    if (data is! List || data.isEmpty) return null;
    final row = data.first;
    if (row is! Map) return null;
    return Map<String, dynamic>.from(row);
  }

  /// إنشاء الطلب. الدالة بتقرأ الأسعار من الداتابيز وترجع صف الطلب كامل.
  /// سعر التوصيل اللي السيرفر بيحسبه دلوقتي: أرخص سعر مندوب متاح
  /// للمسافة، أو السعر القياسي لو مفيش مندوب متاح.
  Future<Map<String, dynamic>> quoteDeliveryFee({
    required String storeId,
    double? lat,
    double? lng,
  }) async {
    final data = await _send('POST', '/rest/v1/rpc/quote_delivery_fee',
        body: {'p_store_id': storeId, 'p_lat': lat, 'p_lng': lng}, auth: true);
    if (data is Map) return data.cast<String, dynamic>();
    if (data is List && data.isNotEmpty) {
      return (data.first as Map).cast<String, dynamic>();
    }
    throw ApiException('رد غير متوقع من السيرفر', code: 'bad_response');
  }

  /// بيتحقق من كود الكوبون على السيرفر وبيرجّع الخصم اللي هيتطبق.
  /// الخصم النهائي بيتحسب في place_order، دي للعرض بس.
  Future<Map<String, dynamic>> couponPreview({
    required String storeId,
    required String code,
    required num subtotal,
  }) async {
    final data = await _send('POST', '/rest/v1/rpc/coupon_preview',
        body: {
          'p_store_id': storeId,
          'p_code': code,
          'p_subtotal': subtotal,
        },
        auth: true);
    if (data is Map) return data.cast<String, dynamic>();
    throw ApiException('رد غير متوقع من السيرفر', code: 'bad_response');
  }

  /// عرض أول طلب: السيرفر بيقول هل العميل لسه مستحق، وبيرجّع النص الجاهز
  /// اللي بيتعرض زي ما هو. مفيش نص عربي متكتب في التطبيق.
  Future<FirstOrderOffer> firstOrderOffer() async {
    final data = await _send('POST', '/rest/v1/rpc/first_order_offer',
        auth: true);
    if (data is Map) {
      return FirstOrderOffer.fromJson(Map<String, dynamic>.from(data));
    }
    if (data is List && data.isNotEmpty && data.first is Map) {
      return FirstOrderOffer.fromJson(
          Map<String, dynamic>.from(data.first as Map));
    }
    return FirstOrderOffer.none;
  }

  /// مواعيد المتجر ووقت التحضير، عشان شاشة الطلب تبني شرائح الوقت.
  /// بترجع null لو المتجر مش موجود أو الطلب فشل.
  Future<Map<String, dynamic>?> storeSchedule(String storeId) async {
    if (storeId.isEmpty) return null;
    try {
      final data = await _send('GET', '/rest/v1/stores', auth: true, query: {
        'select': 'delivery_min_minutes,open_time,close_time,auto_hours',
        'id': 'eq.$storeId',
        'limit': '1',
      });
      if (data is List && data.isNotEmpty && data.first is Map) {
        return Map<String, dynamic>.from(data.first as Map);
      }
    } catch (_) {
      // مش مشكلة: الشاشة بتعرض «دلوقتي» بس.
    }
    return null;
  }

  /// تسعير السلة على السيرفر بالعرض (من غير كوبون). بيرجّع الخصم والإجمالي
  /// النهائي، والإجمالي ده هو اللي بيتعرض للعميل وبيتبعت في place_order
  /// كـp_quoted_total، فمفيش فرق بين اللي شافه واللي اتحسب.
  Future<Map<String, dynamic>> quoteOrder({
    required String storeId,
    required List<Map<String, dynamic>> items,
    double? lat,
    double? lng,
  }) async {
    final data = await _send('POST', '/rest/v1/rpc/quote_order',
        body: {
          'p_store_id': storeId,
          'p_items': items,
          'p_lat': lat,
          'p_lng': lng,
        },
        auth: true);
    if (data is Map) return data.cast<String, dynamic>();
    if (data is List && data.isNotEmpty) {
      return (data.first as Map).cast<String, dynamic>();
    }
    throw ApiException('رد غير متوقع من السيرفر', code: 'bad_response');
  }

  Future<Map<String, dynamic>> placeOrder({
    required String storeId,
    required String address,
    required String paymentMethod,
    required List<Map<String, dynamic>> items,
    double? lat,
    double? lng,
    num? quotedFee,
    num? quotedTotal,
    DateTime? requestedFor,
    String? coupon,
    String? requestId,
    String? phone,
  }) async {
    final data = await _send('POST', '/rest/v1/rpc/place_order',
        body: {
          'p_store_id': storeId,
          'p_address': address,
          'p_payment_method': paymentMethod,
          'p_items': items,
          'p_lat': lat,
          'p_lng': lng,
          'p_quoted_fee': quotedFee,
          'p_quoted_total': quotedTotal,
          'p_requested_for': requestedFor?.toUtc().toIso8601String(),
          'p_coupon': (coupon == null || coupon.trim().isEmpty)
              ? null
              : coupon.trim(),
          'p_request_id': (requestId == null || requestId.trim().isEmpty)
              ? null
              : requestId.trim(),
          'p_phone': (phone == null || phone.trim().isEmpty)
              ? null
              : phone.trim(),
        },
        auth: true);
    final Map<String, dynamic> row;
    if (data is List && data.isNotEmpty) {
      row = (data.first as Map).cast<String, dynamic>();
    } else if (data is Map) {
      row = data.cast<String, dynamic>();
    } else {
      throw ApiException('رد غير متوقع من السيرفر', code: 'bad_response');
    }
    return row;
  }

  /// كود التسليم: السيرفر بيرجّعه لصاحب الطلب بس (العميل)، مش للمندوب
  /// ولا للتاجر. المندوب بياخده من العميل ويدخله في تطبيقه.
  Future<String> deliveryCode(String orderId) async {
    final data = await _send('POST', '/rest/v1/rpc/order_delivery_code',
        body: {'p_order_id': orderId}, auth: true);
    if (data is String) return data.trim();
    if (data is num) return '${data.toInt()}'.padLeft(4, '0');
    if (data is List && data.isNotEmpty) return '${data.first}'.trim();
    if (data is Map && data['order_delivery_code'] != null) {
      return '${data['order_delivery_code']}'.trim();
    }
    return '';
  }

  /// العميل بيلغي الطلب بنفسه، والسيرفر هو اللي بيرفض لو مندوب استلمه.
  /// السبب اختياري، وبيوصل للمتجر مع الإلغاء.
  Future<void> cancelOrder(String orderId, {String? reason}) async {
    await _send('POST', '/rest/v1/rpc/cancel_order',
        body: {
          'p_order_id': orderId,
          'p_reason': (reason == null || reason.trim().isEmpty)
              ? null
              : reason.trim(),
        },
        auth: true);
  }

  /// آخر طلب متسلّم من المتجر ده ولسه العميل ما قيّمهوش.
  Future<Map<String, dynamic>?> pendingRating(String storeId) async {
    if (_session == null) return null;
    final data = await _send('GET', '/rest/v1/orders', auth: true, query: {
      'select': 'id,order_number,order_ratings(id)',
      'store_id': 'eq.$storeId',
      'status': 'eq.done',
      'order': 'created_at.desc',
      'limit': '5',
    });
    if (data is! List) return null;
    await RatedOrders.instance.ensureLoaded();
    for (final row in data) {
      if (row is! Map) continue;
      // طلب قيّمناه من الجهاز ده مش بنسأل عنه تاني.
      if (RatedOrders.instance.contains('${row['id'] ?? ''}')) continue;
      // PostgREST بيرجع null لو مفيش تقييم، أو [] لو العلاقة متعددة.
      final ratings = row['order_ratings'];
      final rated = ratings is List ? ratings.isNotEmpty : ratings != null;
      if (!rated) {
        return Map<String, dynamic>.from(row);
      }
    }
    return null;
  }

  /// تقييم الطلب بعد التسليم. السيرفر بيرفض لو الطلب مش متسلّم أو اتقيّم قبل كده.
  Future<void> rateOrder(String orderId, int stars, String? comment) async {
    try {
      await _send('POST', '/rest/v1/rpc/rate_order', auth: true, body: {
        'p_order_id': orderId,
        'p_stars': stars,
        'p_comment': comment,
      });
    } on ApiException catch (e) {
      // السيرفر بيرفض التقييم التاني بـ already_rated: يعني التقييم وصل
      // قبل كده، فمش خطأ يستاهل نعرضه ولا نسأل العميل تاني.
      if (e.code == 'already_rated' ||
          e.message.toLowerCase().contains('already_rated')) {
        await RatedOrders.instance.add(orderId);
        return;
      }
      rethrow;
    }
    await RatedOrders.instance.add(orderId);
  }

  /// تقييم المندوب بعد التسليم. السيرفر بيرفض لو الطلب مش متسلّم، أو ملوش
  /// مندوب، أو اتقيّم قبل كده. التقييم التاني مش خطأ: معناه إنه وصل قبل كده.
  Future<void> rateDriver(String orderId, int stars, String? comment) async {
    try {
      await _send('POST', '/rest/v1/rpc/rate_driver', auth: true, body: {
        'p_order_id': orderId,
        'p_stars': stars,
        'p_comment': comment,
      });
    } on ApiException catch (e) {
      if (e.code == 'already_rated' ||
          e.message.toLowerCase().contains('already_rated')) {
        await RatedOrders.drivers.add(orderId);
        return;
      }
      rethrow;
    }
    await RatedOrders.drivers.add(orderId);
  }

  /// محادثة الطلب بين العميل والمندوب. السيرفر بيرجّع رسايل الطلب بس
  /// لطرفيه، ومن غير أي رقم تليفون.
  Future<OrderChat> orderChat(String orderId) async {
    final data = await _send('POST', '/rest/v1/rpc/order_messages_list',
        body: {'p_order_id': orderId}, auth: true);
    return OrderChat.fromPayload(data);
  }

  /// إرسال رسالة في محادثة الطلب.
  Future<void> sendOrderMessage(String orderId, String body) async {
    await _send('POST', '/rest/v1/rpc/send_order_message',
        body: {'p_order_id': orderId, 'p_body': body}, auth: true);
  }

  static const String _ordersSelect =
      'id,order_number,store_id,store_name,total,delivery_fee,'
      'status,created_at,taken_at,items,address,customer_lat,customer_lng,'
      'driver_id,driver_lat,driver_lng,driver_seen_at,requested_for,'
      'order_events(status,happened_at)';

  /// طلبات العميل من الأحدث للأقدم، ومعاها خطوات كل طلب.
  ///
  /// دي لقراءة محدودة (شاشة تتبّع الطلب). قائمة «طلباتي» بتستخدم
  /// [ordersPage] عشان تكمل من غير offset.
  Future<List<Map<String, dynamic>>> myOrders({int limit = 20}) async {
    final data = await _send('GET', '/rest/v1/orders', auth: true, query: {
      'select': _ordersSelect,
      'order': 'created_at.desc,id.desc',
      'limit': '$limit',
    });
    if (data is! List) return const [];
    return [
      for (final row in data)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// طلب واحد بمعرّفه من طلبات العميل. بيرجّع null لو مش موجود.
  /// سياسات الداتابيز هي اللي بتحدد مين يقدر يقراه.
  Future<Map<String, dynamic>?> orderById(String id) async {
    if (id.isEmpty) return null;
    final data = await _send('GET', '/rest/v1/orders', auth: true, query: {
      'select': _ordersSelect,
      'id': 'eq.$id',
      'limit': '1',
    });
    if (data is! List || data.isEmpty) return null;
    final row = data.first;
    return row is Map ? Map<String, dynamic>.from(row) : null;
  }

  /// مؤشر الترقيم: وقت الطلب + معرّفه (لما يكون فيه أكتر من طلب في نفس الثانية).
  static String? ordersCursorOf(Map<String, dynamic> order) {
    final createdAt = '${order['created_at'] ?? ''}';
    final id = '${order['id'] ?? ''}';
    if (createdAt.isEmpty || id.isEmpty) return null;
    return '$createdAt|$id';
  }

  /// استعلام صفحة الطلبات. مفصولة عشان تتختبر لوحدها.
  static Map<String, String> ordersPageQuery({
    int limit = 20,
    String? before,
  }) {
    final query = <String, String>{
      'select': _ordersSelect,
      'order': 'created_at.desc,id.desc',
      // واحد زيادة: لو رجع أكتر من حجم الصفحة يبقى فيه أقدم.
      'limit': '${limit + 1}',
    };
    if (before != null && before.contains('|')) {
      final split = before.indexOf('|');
      final createdAt = before.substring(0, split);
      final id = before.substring(split + 1);
      // (created_at < X) OR (created_at = X AND id < Y)
      query['or'] =
          '(created_at.lt.$createdAt,and(created_at.eq.$createdAt,id.lt.$id))';
    }
    return query;
  }

  /// صفحة طلبات العميل من الأحدث للأقدم بترقيم cursor.
  ///
  /// الصفحة اللي بعدها بتبدأ من آخر طلب اتشاف، فطلب جديد يتعمل أثناء القراءة
  /// ما يزحلقش الصفحات ولا يكررها. لو مفيش مؤشر صالح، `hasMore` بتبقى false.
  Future<OrdersPage> ordersPage({int limit = 20, String? before}) async {
    final data = await _send('GET', '/rest/v1/orders',
        auth: true, query: ordersPageQuery(limit: limit, before: before));
    if (data is! List) return OrdersPage.empty;
    final rows = [
      for (final row in data)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    final hasMore = rows.length > limit;
    final kept = hasMore ? rows.sublist(0, limit) : rows;
    final cursor = kept.isEmpty ? null : ordersCursorOf(kept.last);
    return OrdersPage(
      rows: kept,
      // مفيش مؤشر = مفيش صفحة بعدها، حتى لو الرد طويل.
      hasMore: hasMore && cursor != null,
      nextCursor: cursor,
    );
  }

  /// أصناف المنيو الحالية لأزواج (متجر، صنف).
  ///
  /// نداء لكل متجر على حدة، ومطابقة الاسم بالحرف على العميل — مش باستعلام
  /// بالاسم. يعني:
  /// - صنف بنفس الاسم في متجر تاني ما بياخدش سعره ولا بيتلخبط معاه.
  /// - علامات الترقيم في الاسم (أقواس، فواصل، نجوم، تنصيص) بتتعامل حرفيًا:
  ///   مفيش أنماط ولا تهريب نصوص في الاستعلام.
  /// - متجر فشل نداؤه ما بيأثرش على باقي المتاجر.
  /// اللي مش موجود في منيو المتجر ده مش بيرجع، وساعتها الشاشة بتخفي السعر
  /// بدل ما تعرض سعر قديم.
  Future<Map<String, Map<String, dynamic>>> menuItemsFor(
      List<({String storeId, String name})> items) async {
    if (items.isEmpty) return const {};
    final byStore = <String, List<({String storeId, String name})>>{};
    for (final item in items) {
      final id = item.storeId;
      // معرّف فيه فاصلة أو قوس بيتخطى: مايتفسرش كجزء من الاستعلام، والصنف
      // بيتعرض من غير سعر.
      if (id.isEmpty || id.contains(',') || id.contains('(') || id.contains(')')) {
        continue;
      }
      (byStore[id] ??= <({String storeId, String name})>[]).add(item);
    }
    if (byStore.isEmpty) return const {};
    return menuItemsByStore(byStore, (storeId) async {
      final data = await _send('GET', '/rest/v1/menu_items', query: {
        'select': 'name,price,image_url,store_id',
        'store_id': 'eq.$storeId',
      });
      return data is List ? data : const [];
    });
  }

  // ---------- PUSH ----------
  /// المفتاح العام لمفاتيح VAPID بتاعة المشروع (الخاص محفوظ في الدالة على السيرفر).
  static const String vapidPublicKey =
      'BEcPfKsVlKrN8Y41R0pTwZ2atE1dLLCqtFhllUog4DDu2ZeYTPqKXJ0XIm02MJrpC3ncfSu4KzEfommJJuM9z5Q';

  /// بنحفظ اشتراك الإشعارات بتاع الجهاز ده لصاحب الحساب الحالي.
  Future<void> savePushSubscription(Map<String, String> sub) async {
    final uid = userId;
    if (uid == null || uid.isEmpty) return;
    try {
      await _send('POST', '/rest/v1/push_subscriptions', auth: true, body: {
        'user_id': uid,
        'role': 'customer',
        'endpoint': sub['endpoint'],
        'p256dh': sub['p256dh'],
        'auth': sub['auth'],
      });
    } catch (_) {
      // الجهاز ده متسجل قبل كده: السيرفر بيرفض التكرار، وده مش خطأ.
    }
  }

  // ---------- المفضلة ----------
  // جدول `favorites`: صف لكل (مستخدم، متجر) أو (مستخدم، متجر، صنف).
  // store_id بيرجع لـstores(id) وproduct_id بيرجع لـmenu_items(id)،
  // وproduct_id فاضي معناه إن المحفوظ هو المتجر نفسه.

  /// أعمدة المتجر اللي شاشة المفضلة وشاشة المتجر محتاجينها.
  static const String _storeColumns =
      'id,name,category,emoji,rating,delivery_fee,delivery_min_minutes,'
      'delivery_max_minutes,latitude,longitude';

  /// مفضلة الحساب، ومعاها المتجر والصنف عشان الشاشة تعرضهم من غير طلبات زيادة.
  Future<List<Map<String, dynamic>>> fetchFavorites() async {
    final data = await _send('GET', '/rest/v1/favorites', auth: true, query: {
      'select': 'id,store_id,product_id,created_at,'
          'stores($_storeColumns),'
          'menu_items(id,name,price,image_url)',
      'order': 'created_at.desc',
    });
    if (data is! List) return const [];
    return [
      for (final row in data)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// حفظ متجر (من غير productId) أو صنف (بـproductId).
  Future<void> addFavorite({required String storeId, String? productId}) async {
    await _send('POST', '/rest/v1/favorites', auth: true, body: {
      'store_id': storeId,
      'product_id': productId,
    });
  }

  /// شيل متجر (من غير productId) أو صنف (بـproductId) من المفضلة.
  Future<void> removeFavorite({
    required String storeId,
    String? productId,
  }) async {
    final query = <String, String>{'store_id': 'eq.$storeId'};
    if (productId == null || productId.isEmpty) {
      query['product_id'] = 'is.null';
    } else {
      query['product_id'] = 'eq.$productId';
    }
    await _send('DELETE', '/rest/v1/favorites', auth: true, query: query);
  }

  // ---------- العناوين المحفوظة ----------
  // جدول `addresses`: عنوان لكل صف، وواحد بس افتراضي لكل مستخدم.
  // user_id بيتحط أوتوماتيك من `default auth.uid()` في الجدول.

  static const String _addressColumns =
      'id,label,address,lat,lng,is_default,created_at,updated_at';

  Future<List<Map<String, dynamic>>> fetchAddresses() async {
    final data = await _send('GET', '/rest/v1/addresses', auth: true, query: {
      'select': _addressColumns,
      'order': 'created_at.asc',
    });
    if (data is! List) return const [];
    return [
      for (final row in data)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// بيضيف عنوان ويرجّع الصف اللي اتعمل (بمعرّفه ووقت تحديثه).
  Future<Map<String, dynamic>?> addAddress({
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) async {
    final data = await _send(
      'POST',
      '/rest/v1/addresses',
      auth: true,
      extraHeaders: {'Prefer': 'return=representation'},
      body: {
        'label': label,
        'address': address,
        'lat': lat,
        'lng': lng,
      },
    );
    return _firstRow(data);
  }

  /// بيعدّل عنوان ويرجّع الصف بعد التعديل.
  Future<Map<String, dynamic>?> updateAddress(
    String id, {
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) async {
    final data = await _send('PATCH', '/rest/v1/addresses',
        auth: true,
        extraHeaders: {'Prefer': 'return=representation'},
        query: {'id': 'eq.$id'},
        body: {
          'label': label,
          'address': address,
          'lat': lat,
          'lng': lng,
        });
    return _firstRow(data);
  }

  Map<String, dynamic>? _firstRow(dynamic data) {
    if (data is List && data.isNotEmpty && data.first is Map) {
      return Map<String, dynamic>.from(data.first as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<void> setAddressDefault(String id, bool isDefault) async {
    await _send('PATCH', '/rest/v1/addresses',
        auth: true,
        query: {'id': 'eq.$id'},
        body: {'is_default': isDefault});
  }

  Future<void> deleteAddress(String id) async {
    await _send('DELETE', '/rest/v1/addresses',
        auth: true, query: {'id': 'eq.$id'});
  }
}

/// منيو كل متجر لوحده.
///
/// [loadRows] بيتنادى مرة لكل متجر. أي متجر فشل نداؤه بيرجّع فاضي **له بس**،
/// وباقي المتاجر بتكمل — فمشكلة في منيو متجر ما تمنعش عرض باقي الأصناف.
Future<Map<String, Map<String, dynamic>>> menuItemsByStore(
  Map<String, List<({String storeId, String name})>> byStore,
  Future<List<dynamic>> Function(String storeId) loadRows,
) async {
  final results = await Future.wait([
    for (final entry in byStore.entries)
      _menuForStore(entry.key, entry.value, loadRows),
  ]);
  final out = <String, Map<String, dynamic>>{};
  for (final part in results) {
    out.addAll(part);
  }
  return out;
}

Future<Map<String, Map<String, dynamic>>> _menuForStore(
  String storeId,
  List<({String storeId, String name})> items,
  Future<List<dynamic>> Function(String storeId) loadRows,
) async {
  try {
    return menuItemsFromRows(await loadRows(storeId), items);
  } catch (_) {
    // متجر واحد فشل: بيتخطى لوحده.
    return const {};
  }
}

/// فلترة صفوف المنيو على الأزواج المطلوبة بالحرف.
///
/// المفتاح `store_id|name`، والمقارنة مساواة نص كاملة: مفيش أنماط، ومفيش
/// تجاهل لعلامات ترقيم، ومفيش خلط بين متجرين ليهم نفس اسم الصنف.
Map<String, Map<String, dynamic>> menuItemsFromRows(
  List<dynamic> rows,
  List<({String storeId, String name})> items,
) {
  final wanted = {for (final i in items) '${i.storeId}|${i.name}'};
  final out = <String, Map<String, dynamic>>{};
  for (final row in rows) {
    if (row is! Map) continue;
    final key = '${row['store_id'] ?? ''}|${row['name'] ?? ''}';
    if (!wanted.contains(key)) continue;
    out[key] = Map<String, dynamic>.from(row);
  }
  return out;
}

/// سعر من غير أصفار زيادة: 60 -> "60" و 42.5 -> "42.5"
String money(num value) {
  var s = value.toStringAsFixed(2);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  return s;
}

/// رقم مصري زي ما بيتخزن في البروفايل: 01012345678
String? normalizeEgyptPhone(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9+]'), '').replaceAll('+', '');
  if (digits.startsWith('20') && digits.length > 11) digits = digits.substring(2);
  if (digits.length == 10 && digits.startsWith('1')) digits = '0$digits';
  if (!RegExp(r'^01[0-9]{9}$').hasMatch(digits)) return null;
  return digits;
}
