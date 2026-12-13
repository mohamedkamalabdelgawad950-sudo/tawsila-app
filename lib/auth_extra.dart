import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// كل حاجة زيادة على تسجيل الدخول العادي: تأكيد الإيميل، إعادة إرسال
/// الرسالة، الدخول بجوجل، واستلام التوكنات اللي راجعة في عنوان الصفحة.
///
/// الملف ده لوحده عن api.dart عن قصد: بيقرا ويكتب نفس مفتاح الجلسة اللي
/// Api بيستخدمه، وبعدها Api.restore() بيحمّل الجلسة عادي.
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
  static const Duration _timeout = Duration(seconds: 25);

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
    final data = await _post('/auth/v1/token?grant_type=password', {
      'email': email,
      'password': password,
    });
    await _saveSession(data as Map);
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
