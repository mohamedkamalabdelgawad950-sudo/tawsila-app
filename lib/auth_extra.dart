import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'auth_google.dart';

/// كل حاجة زيادة على تسجيل الدخول العادي: تأكيد الإيميل، إعادة إرسال
/// الرسالة، الدخول بجوجل، واستلام التوكنات اللي راجعة في عنوان الصفحة.
///
/// الملف ده لوحده عن api.dart عن قصد: بيقرا ويكتب نفس مفتاح الجلسة اللي
/// Api بيستخدمه، وبعدها Api.restore() بيحمّل الجلسة عادي.
///
/// من دلوقتي الحسابات الجديدة بتتعمل على فايربيز، والتوكن اللي بيرجع منه
/// هو اللي بيتبعت لسوبابيز كـ Bearer (سوبابيز متظبطة تقبل توكنات فايربيز
/// للمشروع ده). الحسابات القديمة فضلت على سوبابيز وبندخلها زي الأول.
/// نتيجة إنشاء حساب: تسجيل جديد ولا حساب موجود؟
class SignUpResult {
  /// الحساب ده اتعمل دلوقتي (مش حساب قديم بنفس الإيميل).
  final bool isNewUser;

  /// الإشارة اللي بنينا عليها (identities موجودة في رد Supabase). لو false
  /// مفيش إشارة موثوقة ومبنبنيش على أي استنتاج.
  final bool signalKnown;

  /// معرّف المستخدم اللي رجع من Supabase.
  final String? userId;

  /// فيه جلسة جاهزة (تأكيد الإيميل مطفي)، ولا محتاج تأكيد الأول.
  final bool hasSession;

  const SignUpResult({
    required this.isNewUser,
    required this.signalKnown,
    required this.userId,
    required this.hasSession,
  });
}

class AuthExtra {
  AuthExtra._();

  static const String _sessionKey = 'td_session';
  static const String _handledKey = 'td_handled_auth_token';
  static const String _fbSessionKey = 'td_fb_session';
  static const Duration _timeout = Duration(seconds: 25);

  // ---------- مفاتيح فايربيز (مفاتيح عامة، مش أسرار) ----------
  static const String _fbKey = 'AIzaSyBC2-P18MTM9N1UkOb2IGNOEasKEi_2-TY';
  static const String _fbSignUpUrl =
      'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$_fbKey';
  static const String _fbSignInUrl =
      'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$_fbKey';
  static const String _fbRefreshUrl =
      'https://securetoken.googleapis.com/v1/token?key=$_fbKey';
  static const String _claimPath = '/functions/v1/firebase-claim';

  /// مفتاح تجربة: مسار فايربيز بيشتغل بس لما الجهاز نفسه يبقى متعلّم
  /// بالمفتاح ده (td_fb_test = true). مش بيتفعّل من لينك، ومش بيتفعّل
  /// لأي مستخدم عادي. التسجيل والدخول غير كده على سوبابيز زي الأول.
  static const String _fbTestKey = 'td_fb_test';
  static bool? _fbGateCache;

  static Future<bool> firebaseEnabled() async {
    final cached = _fbGateCache;
    if (cached != null) return cached;
    var on = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      on = prefs.getBool(_fbTestKey) == true;
    } catch (_) {}
    _fbGateCache = on;
    return on;
  }

  static Map<String, String> get _headers => {
        'apikey': Api.anonKey,
        'Content-Type': 'application/json',
      };

  static Future<dynamic> _post(String path, Map<String, dynamic> body,
      {Map<String, String>? extra}) async {
    final res = await http
        .post(Uri.parse('${Api.base}$path'),
            headers: {..._headers, ...?extra}, body: jsonEncode(body))
        .timeout(_timeout);
    final text = utf8.decode(res.bodyBytes);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = text;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    var message = 'http ${res.statusCode}';
    var code = '';
    if (data is Map) {
      message =
          '${data['msg'] ?? data['message'] ?? data['error_description'] ?? data['error'] ?? message}';
      code = '${data['error_code'] ?? data['code'] ?? data['error'] ?? ''}';
    }
    throw ApiException(message, status: res.statusCode, code: code);
  }

  /// تسجيل حساب جديد بالإيميل.
  ///
  /// `isNewUser` بتفرق بين تسجيل جديد وحساب موجود: Supabase بيرجع نفس الشكل
  /// في الحالتين، والفرق الوحيد المتاح هو إن `identities` بتكون فاضية
  /// للحساب الموجود. لو الحقل نفسه مش موجود، `signalKnown` بتبقى false
  /// وساعتها مبنبنيش على أي استنتاج.
  static Future<SignUpResult> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    if (!await firebaseEnabled()) {
      return _supabaseSignUp(
        name: name,
        phone: phone,
        email: email,
        password: password,
      );
    }
    try {
      return await _firebaseSignUp(
        name: name,
        phone: phone,
        email: email,
        password: password,
      );
    } on ApiException catch (e) {
      if (e.code == 'email_exists') {
        // الكود ده هو اللي arabicError بيترجمه لرسالة "فيه حساب بالبريد ده".
        throw ApiException('فيه حساب بالبريد ده بالفعل.',
            code: 'user_already_exists');
      }
      // فايربيز مش متاح (شبكة): بنكمل على سوبابيز عشان التسجيل ميقفش.
      if (e.status == null) {
        return _supabaseSignUp(
          name: name,
          phone: phone,
          email: email,
          password: password,
        );
      }
      rethrow;
    }
  }

  /// تسجيل حساب جديد على فايربيز، وبعدها بنظبط له claim في سوبابيز.
  static Future<SignUpResult> _firebaseSignUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final data = await _fbJson(_fbSignUpUrl, {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    });
    final idToken = '${data['idToken'] ?? ''}';
    final refreshToken = '${data['refreshToken'] ?? ''}';
    final uid = '${data['localId'] ?? ''}';
    if (idToken.isEmpty || refreshToken.isEmpty || uid.isEmpty) {
      throw ApiException('تعذر إنشاء الحساب. جرب تاني.',
          code: 'signup_failed');
    }

    await _firebaseClaim(idToken);
    final fresh = await _firebaseRefreshTokens(refreshToken);
    final newId = '${fresh['id_token'] ?? ''}';
    final bearer = newId.isEmpty ? idToken : newId;
    // البروفايل في الداتابيز معرّفه uuid، وفايربيز بيدي معرّف تاني،
    // فبنسجل الصف (أو بنجيب الموجود) وبنحفظ الـuuid بتاعه في الجلسة.
    final profileId = await _registerProfile(
      token: bearer,
      name: name,
      phone: phone,
    );
    await _saveFirebaseSession(
      accessToken: bearer,
      refreshToken: '${fresh['refresh_token'] ?? refreshToken}',
      userId: profileId,
      email: email,
      expiresIn: int.tryParse('${fresh['expires_in'] ?? '3600'}') ?? 3600,
    );

    return SignUpResult(
      isNewUser: true,
      signalKnown: true,
      userId: profileId,
      hasSession: true,
    );
  }

  /// الطريقة القديمة (سوبابيز) — سايبينها للحسابات القديمة.
  static Future<SignUpResult> _supabaseSignUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final data = await _post('/auth/v1/signup', {
      'email': email,
      'password': password,
      'data': {'full_name': name, 'phone': phone},
    });
    final map = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    final user = map['user'] is Map
        ? Map<String, dynamic>.from(map['user'] as Map)
        : <String, dynamic>{};
    final identities = user['identities'];
    final userId = '${user['id'] ?? ''}';
    final hasSession = map['access_token'] != null;

    if (hasSession) {
      await _saveSession(map);
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionKey);
    }

    return SignUpResult(
      isNewUser: identities is List && identities.isNotEmpty,
      signalKnown: identities is List,
      userId: userId.isEmpty ? null : userId,
      hasSession: hasSession,
    );
  }

  /// التوكن الحالي من الجلسة المخزنة، أو null لو مفيش جلسة.
  static Future<String?> token() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final session = jsonDecode(raw);
      if (session is Map) {
        final value = '${session['access_token'] ?? ''}';
        return value.isEmpty ? null : value;
      }
    } catch (_) {}
    return null;
  }

  /// معرّف المستخدم في الجلسة المخزنة.
  static Future<String?> sessionUserId() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final session = jsonDecode(raw);
      if (session is Map) {
        final value = '${session['user_id'] ?? ''}';
        return value.isEmpty ? null : value;
      }
    } catch (_) {}
    return null;
  }

  /// نداء REST بجلسة العميل (للإحالة وغيرها).
  static Future<dynamic> authed(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final bearer = await token();
    if (bearer == null) throw ApiException('not_authenticated', code: 'not_authenticated');
    final uri = Uri.parse('${Api.base}$path');
    final headers = {
      ..._headers,
      'Authorization': 'Bearer $bearer',
    };
    late http.Response res;
    if (method == 'GET') {
      res = await http.get(uri, headers: headers).timeout(_timeout);
    } else {
      res = await http
          .post(uri, headers: headers, body: jsonEncode(body ?? {}))
          .timeout(_timeout);
    }
    final text = utf8.decode(res.bodyBytes);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = text;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    throw ApiException('http ${res.statusCode}', status: res.statusCode);
  }

  static Future<void> signIn(String email, String password) async {
    try {
      final data = await _post('/auth/v1/token?grant_type=password', {
        'email': email,
        'password': password,
      });
      await _saveSession(data as Map);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_fbSessionKey);
      return;
    } on ApiException catch (e) {
      // مسار فايربيز مقفول غير في وضع التجربة.
      if (!await firebaseEnabled()) rethrow;
      // سوبابيز رفض البيانات: يمكن يكون حساب جديد على فايربيز.
      if (!_looksLikeBadCredentials(e)) rethrow;
      try {
        await _firebaseSignIn(email: email, password: password);
      } catch (_) {
        throw e;
      }
    }
  }

  static bool _looksLikeBadCredentials(ApiException e) {
    if (e.code == 'email_not_confirmed') return false;
    if (e.status == 400) return true;
    final c = e.code.toLowerCase();
    return c.contains('invalid') || c.contains('credentials');
  }

  /// بيكمّل دخول جوجل: بياخد التوكنات اللي رجعت من نافذة فايربيز
  /// (نص JSON) ويمشي على نفس مسار الحسابات الجديدة: claim، تجديد،
  /// ربط بالإيميل المتأكد، بروفايل، جلسة. بيرجع true لو الجلسة اتخزنت.
  /// لو رجعنا من تحويل جوجل، بنكمّل الدخول هنا. بترجع true لو دخلنا.
  /// نص فاضي معناه مفيش تحويل راجع، مش خطأ.
  static Future<bool> completeFirebaseGoogleRedirect() async {
    final tokens = await googleRedirectTokens();
    if (tokens.isEmpty) return false;
    return completeFirebaseGoogle(tokens);
  }

  /// رسالة فشل الدخول اللي ظهرت وقت تشغيل التطبيق (مثلاً تحويل جوجل
  /// اللي مارجعش). الشاشة بتعرضها مرة واحدة وبعدها بتتفضّى.
  static String? startupError;

  static Future<bool> completeFirebaseGoogle(String tokensJson) async {
    if (tokensJson.isEmpty) return false;
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(tokensJson);
      if (decoded is! Map) return false;
      data = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return false;
    }
    final idToken = '${data['idToken'] ?? ''}';
    if (idToken.isEmpty) {
      throw ApiException('الدخول بجوجل رجع من غير توكن. جرّب تاني.',
          code: 'google_no_id_token');
    }

    // فايربيز على الويب مش بيدّي refresh token، وسوبابيز بتقبل الـID token
    // نفسه كـbearer (third-party auth). فالتوكن هو الجلسة، وتجديده بعد كده
    // بيحصل من SDK في المتصفح (googleIdToken) في _refreshIfNeeded.
    await _firebaseClaim(idToken);
    final bearer = idToken;

    // ربط الحساب القديم: لو فيه حساب سوبابيز بنفس الإيميل المتأكد، الدالة
    // دي بتوصل auth_uid بيه، فالحساب بيرجع لنفس البروفايل ونفس الطلبات.
    // لو مفيش حساب، بترجع no_account وبنكمل تسجيل عادي.
    try {
      await authed('POST', '/rest/v1/rpc/link_verified_email');
    } catch (_) {
      // مش عارفين نربط: بنكمل تسجيل عادي بدل ما الدخول يقف.
    }

    final profileId = await _registerProfile(
      token: bearer,
      name: '',
      phone: '',
    );
    await _saveFirebaseSession(
      accessToken: bearer,
      refreshToken: '',
      userId: profileId,
      email: '',
      expiresIn: 3600,
    );
    return true;
  }

  /// دخول بحساب فايربيز، وبعدها نظبط الـclaim ونجدد التوكن.
  static Future<void> _firebaseSignIn({
    required String email,
    required String password,
  }) async {
    final data = await _fbJson(_fbSignInUrl, {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    });
    final idToken = '${data['idToken'] ?? ''}';
    final refreshToken = '${data['refreshToken'] ?? ''}';
    final uid = '${data['localId'] ?? ''}';
    if (idToken.isEmpty || refreshToken.isEmpty || uid.isEmpty) {
      throw ApiException('الإيميل أو الباسورد غلط.', code: 'invalid_credentials');
    }

    await _firebaseClaim(idToken);
    final fresh = await _firebaseRefreshTokens(refreshToken);
    final newId = '${fresh['id_token'] ?? ''}';
    final bearer = newId.isEmpty ? idToken : newId;
    final profileId = await _registerProfile(
      token: bearer,
      name: '',
      phone: '',
    );
    await _saveFirebaseSession(
      accessToken: bearer,
      refreshToken: '${fresh['refresh_token'] ?? refreshToken}',
      userId: profileId,
      email: email,
      expiresIn: int.tryParse('${fresh['expires_in'] ?? '3600'}') ?? 3600,
    );
  }

  // ---------- أدوات فايربيز ----------

  static Future<Map<String, dynamic>> _fbJson(
    String url,
    Map<String, dynamic> body, {
    bool form = false,
  }) async {
    late http.Response res;
    try {
      if (form) {
        res = await http
            .post(
              Uri.parse(url),
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
              body: Uri(queryParameters: body.map((k, v) => MapEntry(k, '$v')))
                  .query,
            )
            .timeout(_timeout);
      } else {
        res = await http
            .post(Uri.parse(url),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode(body))
            .timeout(_timeout);
      }
    } catch (_) {
      throw ApiException('مفيش اتصال بالسيرفر. اتأكد من النت وجرب تاني.',
          code: 'timeout');
    }
    final text = utf8.decode(res.bodyBytes);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300 && data is Map) {
      return Map<String, dynamic>.from(data);
    }
    var code = 'http_${res.statusCode}';
    if (data is Map && data['error'] is Map) {
      final raw = '${(data['error'] as Map)['message'] ?? ''}';
      code = raw.split(':').first.trim().toLowerCase();
    }
    throw ApiException(_firebaseMessage(code),
        status: res.statusCode, code: code);
  }

  static String _firebaseMessage(String code) {
    switch (code) {
      case 'email_exists':
        return 'الإيميل ده متسجل قبل كده. اضغط "دخول" وسجل بنفس الباسورد.';
      case 'invalid_login_credentials':
      case 'invalid_password':
      case 'email_not_found':
        return 'الإيميل أو الباسورد غلط.';
      case 'weak_password':
        return 'كلمة السر ضعيفة. خليها ٦ حروف أو أكتر.';
      case 'too_many_attempts_try_later':
        return 'محاولات كتير. استنى شوية وجرب تاني.';
      case 'missing_password':
        return 'اكتب كلمة السر.';
      default:
        return 'حصلت مشكلة في تسجيل الدخول. جرب تاني.';
    }
  }

  /// بنسأل دالة السيرفر تحط role=authenticated على الحساب، من غيرها
  /// سوبابيز بيرفض التوكن ويقول permission denied.
  static Future<void> _firebaseClaim(String idToken) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await http
            .post(
              Uri.parse('${Api.base}$_claimPath'),
              headers: {
                'Authorization': 'Bearer $idToken',
                'Content-Type': 'application/json',
              },
              body: '{}',
            )
            .timeout(_timeout);
        if (res.statusCode >= 200 && res.statusCode < 300) return;
      } catch (_) {
        // بنجرب تاني مرة واحدة.
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    }
    throw ApiException('مش قادرين نجهز الحساب على السيرفر. جرب تاني.',
        code: 'claim_failed');
  }

  static Future<Map<String, dynamic>> _firebaseRefreshTokens(
      String refreshToken) {
    return _fbJson(
      _fbRefreshUrl,
      {'grant_type': 'refresh_token', 'refresh_token': refreshToken},
      form: true,
    );
  }

  /// بيجدد التوكن الحالي من فايربيز بنفس refresh token المحفوظ.
  ///
  /// حالة تأكيد البريد بتبقى جوّه التوكن نفسه، فالتوكن اللي اتولد قبل
  /// التأكيد بيفضل شايل false لحد ما يتجدد. بنجدد هنا عشان السيرفر يشوف
  /// الحالة الجديدة على طول بدل ما العميل يستنى لحد ما التوكن يتجدد لوحده.
  static Future<void> refreshCurrentSession() async {
    final s = Api.instance.session;
    if (s == null || s.refreshToken.isEmpty) return;
    if (!await firebaseEnabled()) return;
    final fresh = await _firebaseRefreshTokens(s.refreshToken);
    final idToken = '${fresh['id_token'] ?? ''}';
    if (idToken.isEmpty) return;
    await _saveFirebaseSession(
      accessToken: idToken,
      refreshToken: '${fresh['refresh_token'] ?? s.refreshToken}',
      userId: s.userId,
      email: s.email,
      expiresIn: int.tryParse('${fresh['expires_in'] ?? '3600'}') ?? 3600,
    );
    await Api.instance.restore();
  }

  static Future<void> _saveFirebaseSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
    required String email,
    required int expiresIn,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final session = {
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'expires_at':
          DateTime.now().millisecondsSinceEpoch ~/ 1000 + expiresIn - 60,
      'user_id': userId,
      'email': email,
      'firebase': true,
    };
    await prefs.setString(_sessionKey, jsonEncode(session));
    await prefs.setBool(_fbSessionKey, true);
  }

  /// بنسجل صف البروفايل على السيرفر (دالة register_profile بتعمل ده آمن
  /// وبترجع الصف الموجود لو كان موجود) وبنجيب الـuuid بتاعه.
  static Future<String> _registerProfile({
    required String token,
    required String name,
    required String phone,
  }) async {
    late http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('${Api.base}/rest/v1/rpc/register_profile'),
            headers: {..._headers, 'Authorization': 'Bearer $token'},
            body: jsonEncode({
              'p_full_name': name.isEmpty ? null : name,
              'p_phone': phone.isEmpty ? null : phone,
            }),
          )
          .timeout(_timeout);
    } catch (_) {
      throw ApiException('مفيش اتصال بالسيرفر. اتأكد من النت وجرب تاني.',
          code: 'timeout');
    }
    dynamic data;
    final text = utf8.decode(res.bodyBytes);
    try {
      data = jsonDecode(text);
    } catch (_) {
      data = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300 && data is Map) {
      if (data['ok'] == false) {
        if ('${data['reason']}' == 'phone_taken') {
          // arabicError بيعرض نص الرسالة زي ما هو للكود ده (مفيش كود مخصص
          // للرقم المكرر)، فبنستخدمه عشان المستخدم يشوف السبب الحقيقي.
          throw ApiException('الرقم ده مستخدم في حساب تاني.',
              code: 'confirm_email');
        }
        throw ApiException('مش قادرين نجهز الحساب. جرب تاني.',
            code: 'profile_failed');
      }
      final id = '${data['id'] ?? ''}';
      if (id.isNotEmpty) return id;
    }
    throw ApiException('مش قادرين نجهز الحساب. جرب تاني.',
        code: 'profile_failed');
  }

  static Timer? _keepAlive;

  /// توكن فايربيز عمره ساعة، بنجدده قبل ما ينتهي.
  static Future<void> refreshIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_fbSessionKey) != true) return;
    final raw = prefs.getString(_sessionKey);
    if (raw == null) return;
    Map<String, dynamic> session;
    try {
      session = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }
    final refreshToken = '${session['refresh_token'] ?? ''}';
    final expiresAt = (session['expires_at'] as num?)?.toInt() ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (refreshToken.isEmpty) return;
    if (expiresAt - now > 600) return;
    try {
      final data = await _firebaseRefreshTokens(refreshToken);
      final idToken = '${data['id_token'] ?? ''}';
      if (idToken.isEmpty) return;
      final expiresIn = int.tryParse('${data['expires_in'] ?? '3600'}') ?? 3600;
      session['access_token'] = idToken;
      session['refresh_token'] = '${data['refresh_token'] ?? refreshToken}';
      session['expires_at'] = now + expiresIn - 60;
      await prefs.setString(_sessionKey, jsonEncode(session));
      await Api.instance.restore();
    } catch (_) {
      // بنسيب الجلسة زي ما هي ونجرب تاني في اللفة الجاية.
    }
  }

  /// بيتشغل طول ما التطبيق مفتوح: كل ١٥ دقيقة بيشوف التوكن محتاج تجديد.
  static void startKeepAlive() {
    _keepAlive ??= Timer.periodic(const Duration(minutes: 15), (_) {
      unawaited(refreshIfNeeded());
    });
  }

  /// إعادة إرسال رسالة تأكيد الإيميل.
  static Future<void> resendConfirmation(String email) async {
    await _post('/auth/v1/resend', {'type': 'signup', 'email': email});
  }

  /// هل الدخول بجوجل متفعّل في المشروع؟
  static Future<bool> googleEnabled() async {
    try {
      final res = await http
          .get(Uri.parse('${Api.base}/auth/v1/settings'), headers: _headers)
          .timeout(_timeout);
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map) {
        final ext = data['external'];
        if (ext is Map && ext['google'] == true) return true;
      }
    } catch (_) {
      // لو مش عارفين، بنقول مش متفعّل عشان الشاشة تقول السبب بدل ما تفشل.
    }
    return false;
  }

  /// رابط صفحة الموافقة على جوجل.
  static String googleAuthUrl(String redirectTo) {
    final query = Uri(queryParameters: {
      'provider': 'google',
      'redirect_to': redirectTo,
    }).query;
    return '${Api.base}/auth/v1/authorize?$query';
  }

  /// بياخد التوكنات من عنوان الصفحة (رجوع من لينك التأكيد أو من جوجل)
  /// ويخزنها كجلسة. بيرجع true لو المستخدم بقى داخل.
  static Future<bool> handleRedirect() async {
    final uri = Uri.base;
    final params = <String, String>{};
    if (uri.fragment.isNotEmpty) {
      params.addAll(Uri.splitQueryString(uri.fragment));
    }
    uri.queryParameters.forEach((k, v) => params.putIfAbsent(k, () => v));

    final err = params['error'];
    if (err != null && err.isNotEmpty) {
      throw ApiException(params['error_description'] ?? err, code: err);
    }
    final token = params['access_token'];
    if (token == null || token.isEmpty) return false;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_handledKey) == token) return false;
    await prefs.setString(_handledKey, token);

    await _saveSession({
      'access_token': token,
      'refresh_token': params['refresh_token'] ?? '',
      'expires_in': int.tryParse(params['expires_in'] ?? '') ?? 3600,
      'user': {'id': params['user_id'] ?? '', 'email': params['email'] ?? ''},
    });
    return true;
  }

  /// بعد ما الجلسة تتخزن: بنحمّلها في Api، ولو الحساب (مثلاً حساب جوجل)
  /// ملوش صف بروفايل بنعمله صف أساسي.
  static Future<void> finishRedirect() async {
    await Api.instance.restore();
    try {
      await Api.instance.loadProfile();
    } on ApiException catch (e) {
      if (e.code != 'profile_missing') rethrow;
      await _createProfile();
      await Api.instance.loadProfile();
    }
  }

  static Future<void> _createProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null) return;
    final session = jsonDecode(raw) as Map<String, dynamic>;
    final token = '${session['access_token'] ?? ''}';
    final uid = '${session['user_id'] ?? ''}';
    if (token.isEmpty || uid.isEmpty) return;
    try {
      await http
          .post(
            Uri.parse('${Api.base}/rest/v1/profiles'),
            headers: {
              ..._headers,
              'Authorization': 'Bearer $token',
              'Prefer': 'resolution=merge-duplicates',
            },
            body: jsonEncode({
              'id': uid,
              'role': 'customer',
              'phone': '',
              'full_name': '',
            }),
          )
          .timeout(_timeout);
    } catch (_) {
      // لو الصلاحيات منعت، loadProfile هيقول للمستخدم إن مفيش بروفايل.
    }
  }

  static Future<void> _saveSession(Map data) async {
    final user = data['user'];
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
    final session = {
      'access_token': '${data['access_token'] ?? ''}',
      'refresh_token': '${data['refresh_token'] ?? ''}',
      'expires_at':
          DateTime.now().millisecondsSinceEpoch ~/ 1000 + expiresIn - 60,
      'user_id': '${user is Map ? user['id'] ?? '' : ''}',
      'email': '${user is Map ? user['email'] ?? '' : ''}',
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(session));
  }
}
