import 'dart:async';
import 'dart:js_interop';

/// بتبدأ التحويل لجوجل. مفيش نافذة منبثقة.
@JS('tawsilaGoogleSignIn')
external JSPromise<JSString> _signIn();

/// نتيجة التحويل بعد الرجوع من جوجل.
@JS('tawsilaGoogleRedirectResult')
external JSPromise<JSString> _redirectResult();

/// توكن جديد للحساب الحالي من SDK، لتجديد جلسة فايربيز.
@JS('tawsilaGoogleIdToken')
external JSPromise<JSString> _idToken();

/// بنكتب سبب الفشل الحقيقي في الكونسول عشان يبان وقت التشخيص.
@JS('console.error')
external void _consoleError(JSString message);

/// بتبدأ التحويل لجوجل. لو رجعت من غير ما تحوّل، بنرمي بالسبب.
Future<String> googleFirebaseTokens() async {
  try {
    final result = await _signIn().toDart;
    final text = result.toDart;
    if (text.trim().isEmpty) {
      throw StateError('google_signin_empty_result');
    }
    return text;
  } catch (e) {
    final message = 'google_signin_failed: $e';
    _consoleError(message.toJS);
    throw StateError(message);
  }
}

/// نتيجة التحويل الراجعة من جوجل. نص فاضي معناه مفيش تحويل راجع (زيارة
/// عادية للتطبيق). لو عدّى الوقت من غير رد، بنرمي timeout بدل ما الشاشة
/// تفضل على اللودر.
Future<String> googleRedirectTokens() async {
  try {
    final result = await _redirectResult().toDart.timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw StateError('google_redirect_timeout'),
        );
    return result.toDart;
  } catch (e) {
    final message = 'google_redirect_failed: $e';
    _consoleError(message.toJS);
    throw StateError(message);
  }
}

/// توكن جديد لجلسة فايربيز من SDK في المتصفح. بترجع نص فاضي لو مفيش
/// حساب أو لو حصل خطأ — اللي فوق بيعتبر الفاضي ده خروج.
Future<String> googleIdToken() async {
  try {
    final result = await _idToken().toDart;
    return result.toDart;
  } catch (e) {
    _consoleError('google_id_token_failed: $e'.toJS);
    return '';
  }
}
