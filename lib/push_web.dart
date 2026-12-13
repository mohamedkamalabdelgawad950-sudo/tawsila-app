import 'dart:convert';
import 'dart:js_interop';

@JS('tawsilaRegisterPush')
external JSPromise<JSString?> _registerPush(JSString publicKey);

/// بيسجل service worker الإشعارات، بيطلب الإذن، وبيرجع بيانات الاشتراك
/// (endpoint + p256dh + auth) عشان تتخزن في الداتابيز.
Future<Map<String, String>?> registerPushSubscription(String vapidPublicKey) async {
  try {
    final result = await _registerPush(vapidPublicKey.toJS).toDart;
    final raw = result?.toDart;
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final endpoint = '${decoded['endpoint'] ?? ''}';
    final p256dh = '${decoded['p256dh'] ?? ''}';
    final auth = '${decoded['auth'] ?? ''}';
    if (endpoint.isEmpty || p256dh.isEmpty || auth.isEmpty) return null;
    return {'endpoint': endpoint, 'p256dh': p256dh, 'auth': auth};
  } catch (_) {
    return null;
  }
}
