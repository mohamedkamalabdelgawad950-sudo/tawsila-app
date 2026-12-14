import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'auth_extra.dart';

/// قرار البوابة لحساب فايربيز.
enum VerifyGate {
  /// حساب سوبابيز قديم: البوابة مش بتخصه.
  notRequired,

  /// البريد متأكد (من فايربيز، أو من كاش صالح مربوط بنفس الجلسة).
  verified,

  /// فايربيز قال إن البريد لسه ما اتأكدش.
  unverified,

  /// مش عارفين: مفيش جلسة كاملة أو فايربيز مش متاح. **مش** تأكيد.
  unknown,
}

/// حالة إرسال رسالة التأكيد الأولى بعد التسجيل.
enum VerifySendStatus {
  /// مش معروف (الشاشة اتفتحت من بوابة، مش بعد تسجيل جديد).
  unknown,

  /// اتبعتت فعلًا.
  sent,

  /// الإرسال فشل.
  failed,
}

/// نص الشاشة على حسب حالة الإرسال. ما بنقولش «بعتنا» غير لما الإرسال ينجح.
String verifyIntroText({
  required VerifySendStatus status,
  required String email,
  String? error,
}) {
  switch (status) {
    case VerifySendStatus.sent:
      return 'بعتنا رسالة تأكيد على $email. افتح الرسالة واضغط اللينك، '
          'وبعدين ارجع هنا واضغط "تحققت من البريد".';
    case VerifySendStatus.failed:
      return 'معرفناش نبعت رسالة التأكيد على $email دلوقتي'
          '${error == null || error.isEmpty ? '' : ': $error'}. '
          'اضغط "ابعت الرسالة تاني" تحت.';
    case VerifySendStatus.unknown:
      return 'حسابك على $email محتاج تأكيد البريد الأول. لو الرسالة في بريدك '
          'افتحها واضغط اللينك، وبعدين ارجع هنا واضغط "تحققت من البريد". '
          'ولو ما لاقيتهاش، ابعت رسالة تانية من تحت.';
  }
}

/// نتيجة نداء فايربيز: الحالة والجسم.
typedef VerifyResponse = ({int status, String body});

/// تأكيد بريد الحسابات اللي على فايربيز.
///
/// الملف ده **مش** بيعيد أي حاجة من auth_extra.dart: بيستخدم نفس الجلسة
/// المخزنة (`AuthExtra.token()` و`AuthExtra.sessionUserId()`) وبيضيف حاجتين
/// بس: إرسال رسالة التأكيد من فايربيز، وسؤال فايربيز هل البريد اتأكد.
///
/// قواعد الأمان هنا:
///  * مفيش علامة تأكيد مخزّنة على القرص: الحالة بتتأكد من فايربيز على الجلسة
///    الحالية، والكاش في الذاكرة مربوط بمعرّف الحساب الحالي بس.
///  * أي رد بيتربط بالجلسة اللي بدأتها. لو الحساب أو التوكن اتغيروا أثناء
///    الانتظار، النتيجة بتترمي.
///  * أي حالة مش محلولة = **غير متأكد** (fail closed)، مش العكس.
class AuthVerify {
  AuthVerify._();

  /// نفس المفتاح العام اللي في auth_extra.dart (مفتاح ويب عام، مش سر).
  static const String _fbKey = 'AIzaSyBC2-P18MTM9N1UkOb2IGNOEasKEi_2-TY';

  static const String _sendUrl =
      'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$_fbKey';
  static const String _lookupUrl =
      'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$_fbKey';

  /// مفتاح الجلسة اللي auth_extra.dart بيحطه للحسابات اللي على فايربيز.
  static const String _fbSessionKey = 'td_fb_session';

  static const Duration _timeout = Duration(seconds: 25);

  /// مدة صلاحية الكاش (ثانية). في الذاكرة بس.
  static const int cacheSeconds = 60;

  /// رقم جيل الجلسة: بيزيد مع كل تغيير فعلي (خروج، دخول، تبديل حساب).
  /// الكاش متخزن مع رقم الجيل، وبيبقى مش صالح لو الرقم اتغير — حتى لو
  /// نفس الحساب والتوكن رجعوا زي ما كانوا.
  static int _generation = 0;
  static int? _cachedGeneration;

  /// آخر نتيجة «متأكد» من فايربيز، ومربوطة ببصمة الجلسة اللي جابتها.
  static ({String userId, String token})? _cachedStamp;
  static DateTime? _cachedAt;

  /// بيتنادى من مسارات تغيير الجلسة (خروج/دخول/تبديل حساب). بيمسح الكاش
  /// وبيزوّد رقم الجيل، فأي مدخل قديم ما يبقاش صالح حتى لو البصمة رجعت
  /// زي ما كانت.
  static void invalidateSession() {
    _generation++;
    _clearCache();
  }

  /// رقم الجيل الحالي (للاختبارات والملاحظة).
  static int get sessionGeneration => _generation;

  /// للاختبارات: تصفير الكاش.
  @visibleForTesting
  static void debugResetCache() => _clearCache();

  /// للاختبارات: ساعة بديلة.
  @visibleForTesting
  static DateTime Function() debugNow = DateTime.now;

  /// للاختبارات: بديل النداء الحقيقي.
  @visibleForTesting
  static Future<VerifyResponse> Function(http.Request request)? debugTransport;

  // ---------- نداءات فايربيز (مفصولة عشان تتختبر) ----------

  static http.Request sendRequestFor(String idToken) {
    return http.Request('POST', Uri.parse(_sendUrl))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({
        'requestType': 'VERIFY_EMAIL',
        'idToken': idToken,
      });
  }

  static http.Request lookupRequestFor(String idToken) {
    return http.Request('POST', Uri.parse(_lookupUrl))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({'idToken': idToken});
  }

  static Future<VerifyResponse> _send(http.Request request) async {
    final override = debugTransport;
    if (override != null) return override(request);
    final streamed = await request.send().timeout(_timeout);
    final body = await streamed.stream.bytesToString();
    return (status: streamed.statusCode, body: body);
  }

  // ---------- الجلسة ----------

  static Future<bool> _isFirebaseAccount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_fbSessionKey) == true;
  }

  /// بصمة الجلسة: معرّف الحساب + التوكن. أي رد بيتقبل بس لو البصمة دي
  /// زي ما هي وقت الرد.
  static Future<({String userId, String token})?> _stamp() async {
    final userId = await AuthExtra.sessionUserId();
    final token = await AuthExtra.token();
    if (userId == null || userId.isEmpty) return null;
    if (token == null || token.isEmpty) return null;
    return (userId: userId, token: token);
  }

  // ---------- البوابة ----------

  /// محتاج تأكيد بريد؟
  ///
  /// - حساب سوبابيز قديم: لأ (البوابة بتخص فايربيز بس).
  /// - حساب فايربيز من غير معرّف حساب أو من غير توكن: **أيوه** (fail closed).
  /// - غير كده: بنسأل فايربيز **كل مرة** — مفيش اختصار ولا كاش. الحالة
  ///   اللي بتعدّي لازم تكون حالة الجلسة الحالية (حساب + توكن) من فايربيز
  ///   نفسها، ولو السؤال فشل: **أيوه**.
  /// نفس قرار البوابة كـtrue/false. أي حالة مش معروفة = محتاج تأكيد
  /// (fail closed)، مش العكس.
  static Future<bool> needsVerification() async {
    final result = await gate();
    return result != VerifyGate.notRequired && result != VerifyGate.verified;
  }

  /// قرار البوابة للحساب الحالي.
  ///
  /// الكاش ٦٠ ثانية في الذاكرة بس، ومربوط ببصمة الجلسة (حساب + توكن) اللي
  /// جابت النتيجة. أي بصمة مختلفة = مفيش كاش. فشل النداء = `unknown`
  /// (مش تأكيد) وما بيتحفظش.
  static Future<VerifyGate> gate() async {
    if (!await _isFirebaseAccount()) {
      // حساب سوبابيز قديم: البوابة مش بتخصه، وأي كاش قديم بيتشال.
      _clearCache();
      return VerifyGate.notRequired;
    }
    final stamp = await _stamp();
    if (stamp == null) {
      // خروج أو جلسة ناقصة: الكاش القديم بيتشال في اللحظة دي.
      _clearCache();
      return VerifyGate.unknown; // fail closed
    }

    if (_cacheIsValidFor(stamp)) return VerifyGate.verified;

    try {
      final verified = await checkVerified();
      return verified ? VerifyGate.verified : VerifyGate.unverified;
    } catch (_) {
      return VerifyGate.unknown; // فشل الاتصال مش تأكيد
    }
  }

  /// الكاش صالح بس لو نفس البصمة ونفس المدة. أي اختلاف (حساب أو توكن أو
  /// انتهاء المدة) بيمسح المدخل فورًا — مش بس بيرجّع false.
  static bool _cacheIsValidFor(({String userId, String token}) stamp) {
    final cachedStamp = _cachedStamp;
    final cachedAt = _cachedAt;
    if (cachedStamp == null || cachedAt == null) return false;
    if (_cachedGeneration != _generation ||
        cachedStamp.userId != stamp.userId ||
        cachedStamp.token != stamp.token ||
        debugNow().difference(cachedAt).inSeconds >= cacheSeconds) {
      _clearCache();
      return false;
    }
    return true;
  }

  static void _clearCache() {
    _cachedStamp = null;
    _cachedAt = null;
    _cachedGeneration = null;
  }

  /// إعادة إرسال رسالة تأكيد البريد من فايربيز.
  static Future<void> sendVerificationEmail() async {
    final stamp = await _stamp();
    if (stamp == null) {
      throw ApiException('الجلسة انتهت. سجل دخول تاني.',
          code: 'not_authenticated');
    }
    final response = await _send(sendRequestFor(stamp.token));
    if (response.status < 200 || response.status >= 300) {
      throw ApiException(_messageFor(response.body), code: _codeFor(response.body));
    }
  }

  /// بيسأل فايربيز هل بريد **الجلسة الحالية** اتأكد.
  ///
  /// النتيجة مربوطة ببصمة الجلسة اللي بدأت السؤال: لو الحساب أو التوكن
  /// اتغيروا أثناء الانتظار، بيرجّع false ومش بيعلّم أي حساب.
  static Future<bool> checkVerified() async {
    final started = await _stamp();
    if (started == null) return false;
    // رقم الجيل وقت بداية النداء: لو اتغير أثناء الانتظار (خروج/دخول)
    // النتيجة بتترمي، حتى لو البصمة رجعت زي ما كانت.
    final startedGeneration = _generation;
    final response = await _send(lookupRequestFor(started.token));
    if (response.status < 200 || response.status >= 300) {
      throw ApiException(_messageFor(response.body), code: _codeFor(response.body));
    }

    dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      data = null;
    }
    final users = data is Map ? data['users'] : null;
    final verified = users is List &&
        users.isNotEmpty &&
        users.first is Map &&
        (users.first as Map)['emailVerified'] == true;

    // الجلسة اتغيرت أثناء الانتظار؟ النتيجة مش بتاعة الحساب الحالي.
    final now = await _stamp();
    if (now == null ||
        now.userId != started.userId ||
        now.token != started.token ||
        _generation != startedGeneration) {
      _clearCache();
      return false;
    }
    if (verified) {
      _cachedStamp = started;
      _cachedAt = debugNow();
      _cachedGeneration = _generation;
    } else {
      _clearCache();
    }
    return verified;
  }

  static String _codeFor(String body) {
    try {
      final data = jsonDecode(body);
      if (data is Map) {
        final error = data['error'];
        if (error is Map) return '${error['message'] ?? ''}';
      }
    } catch (_) {}
    return '';
  }

  static String _messageFor(String body) {
    switch (_codeFor(body)) {
      case 'TOO_MANY_ATTEMPTS_TRY_LATER':
        return 'بعتنالك رسايل كتير. استنى شوية وجرب تاني.';
      case 'EMAIL_NOT_FOUND':
        return 'مش لاقيين البريد ده على الحساب.';
      case 'INVALID_ID_TOKEN':
      case 'TOKEN_EXPIRED':
        return 'الجلسة انتهت. سجل دخول تاني.';
      default:
        return 'مش عارفين نكمل دلوقتي. جرب تاني.';
    }
  }
}
