import 'dart:js_interop';

/// دالة معرّفة في web/index.html: بتفتح نافذة جوجل بتاعة فايربيز وبترجع
/// JSON فيه idToken و refreshToken.
@JS('tawsilaGoogleSignIn')
external JSPromise<JSString> _signIn();

/// دالة معرّفة في web/index.html: بترجع توكن جديد للحساب الحالي من SDK،
/// وبترفض لو مفيش حساب داخل.
@JS('tawsilaGoogleIdToken')
external JSPromise<JSString> _idToken();

/// بنكتب سبب الفشل الحقيقي في الكونسول عشان يبان وقت التشخيص.
@JS('console.error')
external void _consoleError(JSString message);

/// بترجع نص JSON زي {"idToken": "...", "refreshToken": "..."}.
/// أي فشل بيترمي للي فوق بالسبب، ومش بيترجع نص فاضي في صمت.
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
