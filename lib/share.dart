import 'auth_nav.dart';

/// رابط التطبيق اللي بيتحط في نص المشاركة.
const String kAppShareBase =
    'https://mohamedkamalabdelgawad950-sudo.github.io/tawsila-app/';

/// بيفتح واتساب على نص جاهز. بيرجع true لو التحويل بدأ.
///
/// على الويب بنفتح wa.me في نفس التاب؛ على الموبايل بترجع false لأن مفيش
/// تحويل للمتصفح من هنا، والشاشة بتقول للمستخدم ينسخ الكود بدل كده.
bool shareToWhatsApp(String message) {
  final url = 'https://wa.me/?text=${Uri.encodeComponent(message)}';
  return openAuthUrl(url);
}
