import 'dart:async';
import 'dart:js_interop';

/// الدخول بجوجل: توكن من Google Identity Services وبعده تسجيل في فايربيز.
@JS('tawsilaGoogleSignIn')
external JSPromise<JSString> _signIn();

/// توكن جديد للحساب الحالي من SDK، لتجديد جلسة فايربيز.
@JS('tawsilaGoogleIdToken')
external JSPromise<JSString> _idToken();

/// بنكتب سبب الفشل الحقيقي في الكونسول عشان يبان وقت التشخيص.
@JS('console.error')
external void _consoleError(JSString message);

/// بترجع JSON فيه idToken. أي فشل بيترمي بالسبب، ومفيش نص فاضي في صمت.
/// لو جوجل أو فايربيز مردّوش في الوقت ده، بنرمي timeout بدل ما الشاشة
/// تفضل على اللودر.
Future<String> googleFirebaseTokens() async {
  try {
    final result = await _signIn().toDart.timeout(
          const Duration(seconds: 60),
          onTimeout: () => throw StateError('google_signin_timeout'),
        );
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
