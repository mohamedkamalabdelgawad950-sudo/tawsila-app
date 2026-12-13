import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth_extra.dart';
import 'share.dart';

/// كود إحالة معلّق: الكود مربوط بمعرّف الحساب اللي **اتسجل فعلًا** (uid من
/// Supabase)، مش بالجهاز ولا بالإيميل. كده مستحيل يتطبق على حساب تاني.
class PendingReferral {
  final String code;

  /// معرّف المستخدم اللي رجع من إنشاء الحساب.
  final String userId;
  final DateTime at;

  const PendingReferral({
    required this.code,
    required this.userId,
    required this.at,
  });

  bool get expired =>
      DateTime.now().difference(at).inDays >= Referral.pendingMaxAgeDays;
}

typedef ReferralApplier = Future<Map<String, dynamic>> Function(String code);

/// كود الإحالة من ناحية العميل.
///
/// قاعدة أساسية: الإيميل لوحده مش دليل على تسجيل جديد. الكود بيتحفظ بس بعد
/// ما إنشاء الحساب يأكد إن ده حساب جديد فعلًا، وبيتربط بالـuid اللي رجع.
/// لو الإشارة مش موثوقة، مفيش حفظ خالص.
///
/// التسجيل نفسه على السيرفر بدالة `apply_referral` (العقد في README).
class Referral {
  static const String _pendingKey = 'td_referral_pending';

  static const int minLength = 4;
  static const int maxLength = 12;

  /// الكود المعلّق بيتشال بعد المدة دي لو الحساب ما دخلش.
  static const int pendingMaxAgeDays = 7;

  /// بينضف الكود: حروف وأرقام بس، وكله حروف كبيرة.
  static String normalize(String input) =>
      input.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();

  static bool isValid(String input) {
    final code = normalize(input);
    return code.length >= minLength && code.length <= maxLength;
  }

  /// بيتنادى بعد إنشاء الحساب. بيحفظ الكود بس لو:
  ///  * العميل كتب كود صالح،
  ///  * ورد Supabase أكد إن ده حساب جديد (`isNewUser`)،
  ///  * والإشارة موثوقة (`signalKnown`) وفيه uid.
  static Future<bool> rememberForNewSignup({
    required String code,
    required bool isNewUser,
    required bool signalKnown,
    required String? userId,
  }) async {
    final clean = normalize(code);
    if (clean.isEmpty) return false;
    if (!signalKnown || !isNewUser) return false;
    if (userId == null || userId.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _pendingKey,
      jsonEncode({
        'code': clean,
        'user_id': userId,
        'at': DateTime.now().toIso8601String(),
      }),
    );
    return true;
  }

  static Future<PendingReferral?> pending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null || raw.isEmpty) return null;
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final code = normalize('${data['code'] ?? ''}');
      final userId = '${data['user_id'] ?? ''}';
      if (code.isEmpty || userId.isEmpty) return null;
      return PendingReferral(
        code: code,
        userId: userId,
        at: DateTime.tryParse('${data['at'] ?? ''}') ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearPending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingKey);
  }

  /// كود العميل نفسه من `profiles.referral_code`. بيرجع null لو العمود لسه
  /// مش متفعّل أو حصل خطأ، وساعتها كارت الكود مبيظهرش.
  static Future<String?> myCode() async {
    final uid = await AuthExtra.sessionUserId();
    if (uid == null) return null;
    try {
      final data = await AuthExtra.authed(
        'GET',
        '/rest/v1/profiles?select=referral_code&id=eq.$uid',
      );
      if (data is List && data.isNotEmpty && data.first is Map) {
        final code = '${(data.first as Map)['referral_code'] ?? ''}'.trim();
        return code.isEmpty ? null : code;
      }
    } catch (_) {
      // العمود لسه مش متفعّل أو مفيش نت.
    }
    return null;
  }

  /// بيسجّل إن الحساب ده اتجاب بكود إحالة. بيرجّع رد السيرفر زي
  /// `{ok: true, referrer: uuid}` أو `{ok: false, reason: ...}`.
  static Future<Map<String, dynamic>> applyOnServer(String code) async {
    final data = await AuthExtra.authed(
      'POST',
      '/rest/v1/rpc/apply_referral',
      body: {'p_code': code},
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List && data.isNotEmpty && data.first is Map) {
      return Map<String, dynamic>.from(data.first as Map);
    }
    return {'ok': false, 'reason': 'bad_response'};
  }

  /// بيتنادى بعد أي تسجيل دخول أو إنشاء حساب ناجح.
  ///
  /// بيطبق الكود **بس** لو الحساب اللي داخل دلوقتي هو نفسه الحساب اللي
  /// اتعمله تسجيل جديد. أي حساب تاني: مفيش نداء والكود بيفضل مستني صاحبه.
  static Future<bool> applyPending({
    String? sessionUserId,
    ReferralApplier? applier,
  }) async {
    final pendingReferral = await pending();
    if (pendingReferral == null) return false;

    if (pendingReferral.expired) {
      await clearPending();
      return false;
    }

    final userId = sessionUserId ?? (await AuthExtra.sessionUserId()) ?? '';
    if (userId.isEmpty) return false; // مفيش جلسة لسه
    if (userId != pendingReferral.userId) return false; // حساب تاني

    final apply = applier ?? applyOnServer;
    try {
      final result = await apply(pendingReferral.code);
      final ok = result['ok'] == true ||
          '${result['reason'] ?? ''}' == 'already_referred';
      if (!ok) return false; // كود غلط أو خلاص متسجل: بيفضل زي ما هو
      await clearPending();
      return true;
    } catch (_) {
      // مفيش نت أو الدالة لسه مش موجودة: الكود بيفضل محفوظ للمرة الجاية.
      return false;
    }
  }

  /// نص مشاركة الكود.
  static String shareMessage({required String code}) =>
      'استخدم كود $code في تطبيق توصيلة واطلب من أشمون:\n$kAppShareBase';
}
