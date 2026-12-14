import 'dart:js_interop';

/// دالة معرّفة في web/index.html: بتفتح نافذة جوجل بتاعة فايربيز وبترجع
/// JSON فيه idToken و refreshToken، أو بترفض لو المستخدم قفل النافذة.
@JS('tawsilaGoogleSignIn')
external JSPromise<JSString> _signIn();

/// بترجع نص JSON زي {"idToken": "...", "refreshToken": "..."}، أو نص فاضي
/// لو مفيش دخول (نافذة مقفولة، أو الحساب مش متاح).
Future<String> googleFirebaseTokens() async {
  try {
    final result = await _signIn().toDart;
    return result.toDart;
  } catch (_) {
    return '';
  }
}
