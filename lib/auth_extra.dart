import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// كل حاجة زيادة على تسجيل الدخول العادي: تأكيد الإيميل، إعادة إرسال
/// الرسالة، الدخول بجوجل، واستلام التوكنات اللي راجعة في عنوان الصفحة.
///
/// الملف ده لوحده عن api.dart عن قصد: بيقرا ويكتب نفس مفتاح الجلسة اللي
/// Api بيستخدمه، وبعدها Api.restore() بيحمّل الجلسة عادي.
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

  /// تسجيل حساب جديد بالإيميل. بيرجع true لو دخل على طول، وfalse لو محتاج
  /// تأكيد الإيميل الأول.
  static Future<bool> signUp({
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
    if (data is Map && data['access_token'] == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionKey);
      return false;
    }
    await _saveSession(data as Map);
    return true;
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
