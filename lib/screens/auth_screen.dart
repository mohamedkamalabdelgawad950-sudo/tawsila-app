import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:keyboard_actions/keyboard_actions.dart';

import '../api.dart';
import '../auth_extra.dart';
import '../auth_google.dart';
import '../verify_return.dart';
import '../auth_verify.dart';
import 'verify_email_screen.dart';
import '../auth_nav.dart';
import '../models/addresses.dart';
import '../models/favorites.dart';
import '../referral.dart';
import '../theme.dart';

class AuthScreen extends StatefulWidget {
  /// رقم الموبايل اللي العميل كتبه في صفحة الطلب، عشان ميكتبهوش تاني.
  final String initialPhone;

  /// بتتنادى لما الشاشة تكون أول شاشة في التطبيق (بوابة الدخول): مفيش
  /// صفحة تحتها نقفلها، فالبوابة هي اللي بتفتح الرئيسية.
  final VoidCallback? onSignedIn;

  const AuthScreen({super.key, this.initialPhone = '', this.onSignedIn});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _referral = TextEditingController();

  bool _signup = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  /// الإيميل اللي اتسجل ومستني تأكيد.
  String? _pendingEmail;

  /// إيميل محتاج إعادة إرسال رسالة التأكيد (بعد محاولة دخول قبل التأكيد).
  String? _resendFor;

  @override
  void initState() {
    super.initState();
    _phone.text = widget.initialPhone;
  }

  /// زر جوجل الحقيقي رجّع توكن من الصفحة: بنكمّل على نفس مسار الحساب
  /// الجديد (claim ثم بروفايل ثم جلسة) وبعدها بنفتح الرئيسية.
  Future<void> _googleTokens(String tokensJson) async {
    setState(() {
      _error = null;
      _notice = null;
      _busy = true;
    });
    try {
      final ok = await AuthExtra.completeFirebaseGoogle(tokensJson);
      if (!ok) {
        throw ApiException('الدخول بجوجل رجع من غير جلسة. جرّب تاني.',
            code: 'google_no_session');
      }
      AuthVerify.invalidateSession();
      await AuthExtra.finishRedirect();
      if (!mounted) return;
      setState(() => _busy = false);
      _finish();
    } catch (e) {
      debugPrint('google credential sign-in failed: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = (e is ApiException && e.code.startsWith('google_'))
            ? 'الدخول بجوجل مش شغال دلوقتي. جرّب تاني بعد شوية، أو كمّل بالإيميل وكلمة السر.'
            : arabicError(e);
      });
    }
  }

  /// سبب فشل الدخول بجوجل جاي من الصفحة نفسها (جوجل أو فايربيز).
  /// بنقوله للعميل بدل ما الزر يفضل ساكت.
  void _googleFailed(String message) {
    debugPrint('google sign-in failed: $message');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error =
          'الدخول بجوجل مش شغال دلوقتي. جرّب تاني بعد شوية، أو كمّل بالإيميل وكلمة السر.';
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _pass.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim().toLowerCase();
    final pass = _pass.text;
    final name = _name.text.trim();
    final phone = normalizeEgyptPhone(_phone.text);

    if (_signup) {
      if (name.length < 2) {
        setState(() => _error = 'اكتب اسمك.');
        return;
      }
      if (phone == null) {
        setState(() => _error = 'اكتب رقم موبايل مصري صح، مثال 01012345678');
        return;
      }
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'اكتب بريد إلكتروني صح.');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'كلمة السر ٦ حروف على الأقل.');
      return;
    }

    setState(() {
      _error = null;
      _notice = null;
      _resendFor = null;
      _busy = true;
    });

    try {
      final typedCode = Referral.normalize(_referral.text);
      if (_signup) {
        final result = await AuthExtra.signUp(
          name: name,
          phone: phone!,
          email: email,
          password: pass,
        );
        // جلسة جديدة بعد التسجيل: أي كاش تحقق قديم ما يبقاش صالح.
        AuthVerify.invalidateSession();
        // الكود بيتحفظ بس لو ده تسجيل جديد فعلًا وبإشارة موثوقة، ومربوط
        // بالـuid اللي رجع. حساب موجود بنفس الإيميل: مفيش حفظ خالص.
        if (typedCode.isNotEmpty) {
          await Referral.rememberForNewSignup(
            code: typedCode,
            isNewUser: result.isNewUser,
            signalKnown: result.signalKnown,
            userId: result.userId,
          );
        }
        if (!result.hasSession) {
          // الحساب اتعمل بس محتاج تأكيد الإيميل قبل ما يشتغل.
          if (!mounted) return;
          setState(() {
            _busy = false;
            _pendingEmail = email;
          });
          return;
        }
        // حساب فايربيز: البريد لازم يتأكد قبل أي استخدام.
        if (await AuthVerify.needsVerification()) {
          if (!mounted) return;
          setState(() => _busy = false);
          // رسالة التأكيد الأولى: بنبعتها هنا صريحًا. مسار التسجيل الموجود
          // مش بينادي sendOobCode، فمفيش رسالة بتتبعت لوحده.
          var status = VerifySendStatus.sent;
          String? sendError;
          try {
            await AuthVerify.sendVerificationEmail();
          } catch (e) {
            status = VerifySendStatus.failed;
            sendError = arabicError(e);
          }
          if (!mounted) return;
          final ok = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => VerifyEmailScreen(
                email: email,
                initialStatus: status,
                initialError: sendError,
              ),
            ),
          );
          if (!mounted) return;
          if (ok != true) {
            // العميل رجع من غير تأكيد: بنهيّئ حسابه صح (جلسة + بروفايل
            // الحساب الحالي + مفضلته وعناوينه) من غير أي إرسال إحالة.
            final outcome = await afterVerifyReturn(
              restoreSession: () => Api.instance.restore(),
              clearCachedProfile: () => Api.instance.clearCachedProfile(),
              loadProfile: () => Api.instance.loadProfile(),
              restoreFavorites: () => Favorites.instance.restore(),
              restoreAddresses: () => Addresses.instance.restore(),
              saveReferralLocally: () async {
                if (typedCode.isEmpty) return;
                await Referral.rememberForNewSignup(
                  code: typedCode,
                  isNewUser: result.isNewUser,
                  signalKnown: result.signalKnown,
                  userId: result.userId,
                );
              },
            );
            if (!mounted) return;
            unawaited(Favorites.instance.syncWithAccount());
            unawaited(Addresses.instance.syncWithAccount());
            setState(() {
              _busy = false;
              _signup = false; // مش تسجيل جديد تاني
            });
            if (!outcome.profileReady) {
              // بروفايله لسه بيتجهز: حالة انتظار صريحة، من غير بيانات
              // حساب تاني ومن غير ما نرغّمه على تسجيل جديد.
              setState(
                () => _notice =
                    'حسابك اتسجل بالفعل، وبروفايله لسه بيتجهز. '
                    'استنى لحظة وجرب تاني — بريدك لسه محتاج تأكيد.',
              );
              return;
            }
            // يخرج من فورم التسجيل ويتصفح كحساب داخل لكن بريده مش مؤكد.
            _finish();
            return;
          }
        }
      } else {
        await AuthExtra.signIn(email, pass);
        // جلسة جديدة: أي كاش تحقق قديم ما يبقاش صالح.
        AuthVerify.invalidateSession();
      }
      // الجلسة اتخزنت في الملف، بنخلي Api يحمّلها ويقرا البروفايل.
      await Api.instance.restore();
      await Api.instance.loadProfile();
      // كود الإحالة بيتسجل بس لو الحساب مؤكد. حساب فايربيز لسه ما أكدش
      // بريده: مفيش إرسال خالص (الكود بيفضل محفوظ لحد التأكيد).
      final referralGate = await AuthVerify.gate();
      if (referralGate == VerifyGate.verified ||
          referralGate == VerifyGate.notRequired) {
        await Referral.applyPending();
      }
      if (!mounted) return;
      // مفضلة وعناوين الحساب اللي دخل دلوقتي، ومزامنتهم في الخلفية.
      await Favorites.instance.restore();
      await Addresses.instance.restore();
      unawaited(Favorites.instance.syncWithAccount());
      unawaited(Addresses.instance.syncWithAccount());
      if (!mounted) return;
      _finish();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = arabicError(e);
        if (e is ApiException && e.code == 'email_not_confirmed') {
          _resendFor = email;
        }
      });
    }
  }

  /// خلص الدخول: بنبلّغ البوابة لو الشاشة هي أول شاشة، وإلا بنقفل زي الأول.
  void _finish() {
    final done = widget.onSignedIn;
    if (done != null) {
      done();
      return;
    }
    Navigator.pop(context, true);
  }

  Future<void> _google() async {
    setState(() {
      _error = null;
      _notice = null;
      _busy = true;
    });
    try {
      // ١) فايربيز بجوجل: الحساب جاي من جوجل ومتأكد، فمش محتاج رسالة تأكيد.
      final tokens = await googleFirebaseTokens();
      if (tokens.isNotEmpty) {
        final ok = await AuthExtra.completeFirebaseGoogle(tokens);
        if (ok) {
          AuthVerify.invalidateSession();
          await AuthExtra.finishRedirect();
          if (!mounted) return;
          setState(() => _busy = false);
          Navigator.pop(context, true);
          return;
        }
      }
      // ٢) المسار القديم (سوبابيز) — سايبينه شغال لحد ما فايربيز يتثبت
      // على حسابات حقيقية.
      final enabled = await AuthExtra.googleEnabled();
      if (!enabled) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'الدخول بجوجل لسه مش متفعّل. كمّل بالإيميل دلوقتي.';
        });
        return;
      }
      // رابط الرجوع بعد جوجل: نفس صفحة التطبيق من غير أي باراميترات.
      final here = '${Uri.base.origin}${Uri.base.path}';
      final started = openAuthUrl(AuthExtra.googleAuthUrl(here));
      if (!started && mounted) {
        setState(() {
          _busy = false;
          _error = 'الدخول بجوجل شغال من نسخة المتصفح. افتح التطبيق من اللينك.';
        });
      }
    } catch (e) {
      // التفاصيل التقنية في الكونسول بس، واللي على الشاشة جملة يفهمها العميل.
      debugPrint('google sign-in failed: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = (e is ApiException && e.code.startsWith('google_'))
            ? 'الدخول بجوجل مش شغال دلوقتي. جرّب تاني بعد شوية، أو كمّل بالإيميل وكلمة السر.'
            : arabicError(e);
      });
    }
  }

  Future<void> _resend(String email) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await AuthExtra.resendConfirmation(email);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _notice = 'بعتنالك رسالة التأكيد تاني على $email.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = arabicError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_pendingEmail != null) return _pendingScreen(_pendingEmail!);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(_signup ? 'حساب جديد' : 'تسجيل الدخول'),
          backgroundColor: _orange,
          foregroundColor: AppColors.text,
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 8),
            const Text('🛵', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 8),
            Text(
              _signup
                  ? 'اعمل حساب جديد وابدأ تطلب.'
                  : 'سجّل دخولك عشان تقدر تطلب.',
              style: const TextStyle(fontSize: 15, color: Colors.black54),
            ),
            const SizedBox(height: 18),
            _googleButton(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Divider(color: Colors.grey.shade300)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'أو بالإيميل',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ),
                Expanded(child: Divider(color: Colors.grey.shade300)),
              ],
            ),
            const SizedBox(height: 14),
            if (_signup) ...[
              _label('الاسم'),
              TextField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: _decoration('اسمك'),
              ),
              const SizedBox(height: 14),
              _label('رقم الموبايل'),
              KeyboardActions.done(
                enabled: defaultTargetPlatform == TargetPlatform.iOS,
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textInputAction: TextInputAction.next,
                  decoration: _decoration('01xxxxxxxxx'),
                ),
              ),
              const SizedBox(height: 14),
            ],
            _label('البريد الإلكتروني'),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              decoration: _decoration('name@example.com'),
            ),
            const SizedBox(height: 14),
            _label('كلمة السر'),
            TextField(
              controller: _pass,
              obscureText: true,
              textDirection: TextDirection.ltr,
              onSubmitted: (_) {
                if (!_busy) _submit();
              },
              decoration: _decoration('••••••••'),
            ),
            if (_signup) ...[
              const SizedBox(height: 14),
              _label('كود إحالة (اختياري)'),
              TextField(
                controller: _referral,
                textCapitalization: TextCapitalization.characters,
                textDirection: TextDirection.ltr,
                decoration: _decoration('مثال: A1B2C3D4'),
              ),
            ],
            if (_notice != null) ...[
              const SizedBox(height: 12),
              Text(
                _notice!,
                style: const TextStyle(color: Colors.green, fontSize: 13),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
              if (_resendFor != null) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy ? null : () => _resend(_resendFor!),
                  child: const Text(
                    'ابعتلي رسالة التأكيد تاني',
                    style: TextStyle(color: AppColors.primaryInk),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.text,
                      ),
                    )
                  : Text(_signup ? 'إنشاء الحساب' : 'دخول'),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _signup = !_signup;
                        _error = null;
                        _notice = null;
                        _resendFor = null;
                      }),
                child: Text(
                  _signup
                      ? 'عندك حساب بالفعل؟ سجّل دخول'
                      : 'مفيش حساب؟ اعمل حساب',
                  style: const TextStyle(color: AppColors.primaryInk),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شاشة "افتح بريدك وأكد الحساب" بعد التسجيل.
  Widget _pendingScreen(String email) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تأكيد البريد'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 20),
          const Text('📧', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 14),
          Text(
            'بعتنالك رسالة تأكيد على $email',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'افتح الرسالة واضغط على لينك التأكيد، وبعدها سجّل دخول. '
            'لو مش لاقيها بص في مجلد الرسائل غير المرغوب فيها (Spam).',
            style: TextStyle(fontSize: 14, color: Colors.black54),
          ),
          if (_notice != null) ...[
            const SizedBox(height: 12),
            Text(
              _notice!,
              style: const TextStyle(color: Colors.green, fontSize: 13),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : () => _resend(email),
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.text,
                    ),
                  )
                : const Text('ابعتلي الرسالة تاني'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _pendingEmail = null;
                    _signup = false;
                    _error = null;
                    _notice = null;
                    _email.text = email;
                  }),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: AppColors.primaryInk,
              side: const BorderSide(color: _orange),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('أكدت؟ سجّل دخول'),
          ),
        ],
      ),
    );
  }

  /// زر جوجل: على الويب ده زر جوجل الحقيقي جوه platform view (الدوسة
  /// بتوصل لجوجل نفسها)، وعلى الموبايل زر عادي بيكمّل بالمسار القديم.
  Widget _googleButton() => googleSignInWidget(
    enabled: !_busy,
    onTokens: _googleTokens,
    onError: _googleFailed,
    onUnavailable: _google,
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, color: Colors.black54),
    ),
  );

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.grey.shade300),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.grey.shade300),
    ),
  );
}
