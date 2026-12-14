import 'api.dart';

/// قرار إرسال كود الإحالة **عند نقطة الإرسال نفسها**.
///
/// مطابقة معرّف الحساب لوحدها مش دليل إن إيميل الحساب ده هو اللي اتأكد.
/// لازم:
///  * تحقق طازج من فايربيز (`reVerified`) اتعمل بعد ما الجلسة استقرت،
///  * ونفس الحساب اللي اتأكد هو الحساب الحالي (`verifiedAccountId == currentAccountId`)،
///  * وبروفايل مربوط بنفس الحساب (`profileId == currentAccountId`).
bool canSendReferral({
  required String? verifiedAccountId,
  required String? currentAccountId,
  required String? profileId,
  required bool reVerified,
}) {
  if (!reVerified) return false;
  if (verifiedAccountId == null || verifiedAccountId.isEmpty) return false;
  if (currentAccountId == null || currentAccountId.isEmpty) return false;
  if (verifiedAccountId != currentAccountId) return false;
  if (profileId == null || profileId.isEmpty) return false;
  if (profileId != currentAccountId) return false;
  return true;
}

/// نتيجة تهيئة الحساب بعد الرجوع من شاشة التأكيد قبل التأكيد.
class VerifyReturnResult {
  /// بروفايل الحساب الحالي جاهز؟
  final bool profileReady;

  /// كود سبب عدم الجاهزية (`profile_missing` مثلًا).
  final String? profileError;

  const VerifyReturnResult({required this.profileReady, this.profileError});
}

/// الخطوات المسموحة لما العميل يرجع من شاشة التأكيد **قبل** ما يأكد بريده.
///
/// الترتيب مقصود:
///  1. استعادة الجلسة المحفوظة.
///  2. مسح أي بروفايل مخزّن لحساب سابق.
///  3. تحميل بروفايل الحساب الحالي بس.
///  4. استعادة المفضلة والعناوين في نطاق الحساب الحالي (كل واحدة بتعيد
///     المفتاح من معرّف الحساب وبتفضّي حالتها قبل التحميل).
///  5. حفظ كود الإحالة **محليًا** مربوط بهوية التسجيل.
///
/// **مفيش أي إرسال إحالة هنا عن قصد:** الدالة دي مش بتاخد أي دالة إرسال
/// (`applyReferral`)، فالفرع ده مستحيل يبعت إحالة للسيرفر — مش بالنية بس،
/// بغياب القدرة. الإرسال بيحصل بعد التأكيد + register_profile + رجوع الـUUID.
Future<VerifyReturnResult> afterVerifyReturn({
  required Future<void> Function() restoreSession,
  required Future<void> Function() clearCachedProfile,
  required Future<void> Function() loadProfile,
  required Future<void> Function() restoreFavorites,
  required Future<void> Function() restoreAddresses,
  required Future<void> Function() saveReferralLocally,
}) async {
  await restoreSession();
  // مفيش أي بروفايل لحساب سابق في الذاكرة.
  await clearCachedProfile();

  var profileReady = true;
  String? profileError;
  try {
    await loadProfile();
  } on ApiException catch (e) {
    profileReady = false;
    profileError = e.code.isEmpty ? 'profile_missing' : e.code;
  } catch (_) {
    profileReady = false;
    profileError = 'unknown';
  }

  await restoreFavorites();
  await restoreAddresses();
  // محلي بس، ومربوط بهوية التسجيل الأصلية.
  await saveReferralLocally();

  return VerifyReturnResult(
    profileReady: profileReady,
    profileError: profileError,
  );
}
