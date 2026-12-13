import 'dart:js_interop';

/// دالة بسيطة معرّفة في web/index.html بتحوّل الصفحة لنفس التاب.
@JS('tawsilaGoTo')
external void _goTo(JSString url);

/// بيرجع true لو التحويل بدأ.
bool openAuthUrl(String url) {
  try {
    _goTo(url.toJS);
    return true;
  } catch (_) {
    return false;
  }
}
