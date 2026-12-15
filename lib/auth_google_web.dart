import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// الدخول بجوجل على الويب.
///
/// الزر اللي العميل بيدوس عليه زر جوجل حقيقي (Google Identity Services)
/// جوه عنصر DOM بيرسمه فلاتر نفسه كـplatform view، فالدوسة بتوصل لجوجل
/// من غير أي نافذة منبثقة أو تحويل للصفحة.
///
/// السلسلة كلها جوه الصفحة: جوجل بترجع credential، والصفحة بتسجّل بيه في
/// فايربيز وبتاخد ID token، وبعدها بتبعت التوكن لفلاتر في نص JSON.
/// التوكن مابيعديش على أي حاجة برّه الصفحة.

const String _viewType = 'tawsila-google-button';
const String _hostId = 'tawsila-google-host';

@JS('tawsilaGoogleSetCallback')
external void _setJsCallback(JSFunction fn);

@JS('tawsilaGoogleMountButton')
external JSPromise<JSString> _mountButton(JSString hostId);

@JS('tawsilaGoogleIdToken')
external JSPromise<JSString> _jsIdToken();

@JS('console.error')
external void _consoleError(JSString message);

bool _factoryRegistered = false;

/// بيسجّل مصنع العنصر مرة واحدة. لازم يتنادى برّه build.
void _registerFactory() {
  if (_factoryRegistered) return;
  _factoryRegistered = true;
  ui_web.platformViewRegistry.registerViewFactory(
    _viewType,
    (int viewId, {Object? params}) {
      final host = web.HTMLDivElement()
        ..id = _hostId
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'flex'
        ..style.alignItems = 'center'
        ..style.justifyContent = 'center';
      return host;
    },
  );
}

/// زر الدخول بجوجل. بيرسم زر جوجل الحقيقي، ولما الدخول يخلص بينادي
/// [onTokens] بنص JSON فيه idToken، أو [onError] بسبب الفشل.
Widget googleSignInWidget({
  required bool enabled,
  required Future<void> Function(String tokensJson) onTokens,
  required void Function(String message) onError,
  required VoidCallback onUnavailable,
}) {
  _registerFactory();
  return _GoogleSignInButton(
    enabled: enabled,
    onTokens: onTokens,
    onError: onError,
  );
}

class _GoogleSignInButton extends StatefulWidget {
  const _GoogleSignInButton({
    required this.enabled,
    required this.onTokens,
    required this.onError,
  });

  final bool enabled;
  final Future<void> Function(String tokensJson) onTokens;
  final void Function(String message) onError;

  @override
  State<_GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<_GoogleSignInButton> {
  bool _unavailable = false;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    // الصفحة بتبعت نتيجة الدخول هنا. مفيش أي حاجة بتتنادى وقت التحميل،
    // فالرسالة الحمراء مبتظهرش غير بعد دوسة حقيقية.
    _setJsCallback(((JSString payload) {
      _onPayload(payload.toDart);
    }).toJS);
    WidgetsBinding.instance.addPostFrameCallback((_) => _mount());
  }

  /// بنستنى لحد ما العنصر يبقى جوه الصفحة وبعدين نرسم زر جوجل جواه.
  /// لو SDK جوجل لسه بيحمّل بنعيد المحاولة بدل ما نفشل على طول.
  Future<void> _mount() async {
    if (!mounted) return;
    _tries++;
    String reason;
    try {
      final result = await _mountButton(_hostId.toJS).toDart;
      reason = result.toDart;
    } catch (e) {
      reason = '$e';
    }
    if (!mounted) return;
    if (reason.isEmpty) return;
    if (_tries < 20) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      await _mount();
      return;
    }
    _consoleError('google_button_mount_failed: $reason'.toJS);
    setState(() => _unavailable = true);
  }

  void _onPayload(String payload) {
    if (!mounted) return;
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) {
        widget.onError('google_bad_payload');
        return;
      }
      data = Map<String, dynamic>.from(decoded);
    } catch (_) {
      widget.onError('google_bad_payload');
      return;
    }
    if (data['ok'] != true) {
      final reason = '${data['error'] ?? ''}';
      widget.onError(reason.isEmpty ? 'google_signin_failed' : reason);
      return;
    }
    final token = '${data['idToken'] ?? ''}';
    if (token.isEmpty) {
      widget.onError('google_empty_token');
      return;
    }
    widget.onTokens(jsonEncode({'idToken': token}));
  }

  @override
  Widget build(BuildContext context) {
    if (_unavailable) {
      return const SizedBox(
        height: 52,
        child: Center(
          child: Text(
            'الدخول بجوجل مش متاح دلوقتي. كمّل بالإيميل.',
            style: TextStyle(fontSize: 13, color: Color(0xFF6B6B6B)),
          ),
        ),
      );
    }
    return SizedBox(
      height: 52,
      child: HtmlElementView(viewType: _viewType),
    );
  }
}

/// على الويب الدخول بقى من الزر نفسه، فالمسار القديم مش مستخدم.
Future<String> googleFirebaseTokens() async {
  throw StateError('google_web_button_required');
}

/// نتيجة التحويل القديمة: مفيش تحويل على الويب من دلوقتي.
Future<String> googleRedirectTokens() async => '';

/// توكن جديد للحساب الحالي من SDK في المتصفح، لتجديد جلسة فايربيز.
/// بترجع نص فاضي لو مفيش حساب أو لو حصل خطأ.
Future<String> googleIdToken() async {
  try {
    final result = await _jsIdToken().toDart;
    return result.toDart;
  } catch (e) {
    _consoleError('google_id_token_failed: $e'.toJS);
    return '';
  }
}
