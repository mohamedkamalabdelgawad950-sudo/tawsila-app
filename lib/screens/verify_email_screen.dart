import 'package:flutter/material.dart';

import '../api.dart';
import '../auth_extra.dart';
import '../auth_verify.dart';
import '../models/addresses.dart';
import '../models/favorites.dart';
import '../referral.dart';
import '../verify_return.dart';
import '../theme.dart';

const _orange = Color(0xFFFF6B00);

/// شاشة انتظار تأكيد البريد.
///
/// بتظهر بعد التسجيل، وبتفضل بوابة لحد ما فايربيز يقول إن البريد اتأكد.
/// بتستخدم نفس الجلسة المخزنة (مفيش تسجيل خروج ودخول).
class VerifyEmailScreen extends StatefulWidget {
  final String email;

  /// حالة إرسال الرسالة الأولى (بعد التسجيل). `unknown` لما الشاشة تتفتح
  /// من بوابة بدل التسجيل.
  final VerifySendStatus initialStatus;

  /// سبب فشل الإرسال الأول (لو فشل).
  final String? initialError;

  /// لو true، الشاشة اتفتحت من بوابة (مش بعد تسجيل جديد).
  final bool fromGate;

  const VerifyEmailScreen({
    super.key,
    required this.email,
    this.initialStatus = VerifySendStatus.unknown,
    this.initialError,
    this.fromGate = false,
  });

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _busy = false;
  String? _error;
  String? _notice;
  late VerifySendStatus _status;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _sendError = widget.initialError;
  }

  Future<void> _resend() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await AuthVerify.sendVerificationEmail();
      if (!mounted) return;
      setState(() {
        _status = VerifySendStatus.sent;
        _sendError = null;
        _notice = 'بعتنالك رسالة التأكيد تاني على ${widget.email}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = VerifySendStatus.failed;
        _sendError = arabicError(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final verified = await AuthVerify.checkVerified();
      if (!mounted) return;
      if (!verified) {
        setState(() => _error = 'البريد لسه ما اتأكدش. افتح الرسالة من بريدك '
            'واضغط اللينك، وبعدين ارجع هنا واضغط "تحققت من البريد".');
        return;
      }
      // التوكن اللي في إيدنا اتولد قبل التأكيد، فممكن يكون لسه شايل
      // email_verified=false. بنجدد الجلسة دلوقتي، قبل أي طلب، عشان
      // السيرفر يشوف الحالة الجديدة فورًا. لو فشل التجديد، التحقق اللي
      // تحت هيمنع الإرسال بدل ما يعدي بحالة قديمة.
      try {
        await AuthExtra.refreshCurrentSession();
      } catch (_) {
        // التحقق اللي تحت بيغطي الحالة دي.
      }

      // الجلسة اللي اتأكدت: بنسجّل معرّف حسابها عشان نتأكد إنها هي نفسها
      // اللي هنبعت لها الإحالة.
      final verifiedAccountId = Api.instance.userId;

      // اتأكد: بنحمّل الجلسة والبروفايل اللي عندنا أصلاً، من غير أي كتابة.
      await Api.instance.restore();
      var profileReady = true;
      try {
        await Api.instance.loadProfile();
      } catch (_) {
        // البروفايل بيتسجل في مسار التسجيل؛ هنا مش بننشئ حاجة.
        profileReady = false;
      }
      await Favorites.instance.restore();
      await Addresses.instance.restore();
      if (!mounted) return;

      // تحقق نهائي **عند نقطة الإرسال**: من فايربيز تاني، وعلى نفس الحساب،
      // وبعد ما البروفايل يكون مربوط. أي تغيير في الجلسة = مفيش إرسال.
      var reVerified = false;
      try {
        reVerified = await AuthVerify.checkVerified();
      } catch (_) {
        reVerified = false;
      }
      if (!mounted) return;
      final canSend = canSendReferral(
        verifiedAccountId: verifiedAccountId,
        currentAccountId: Api.instance.userId,
        profileId: profileReady ? Api.instance.profile?.id : null,
        reVerified: reVerified,
      );
      if (canSend) {
        // الكود المحفوظ بيتستكمل لنفس التسجيل، من غير تسجيل دخول تاني.
        await Referral.applyPending();
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تأكيد البريد'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 12),
          const Text('📬', style: TextStyle(fontSize: 52)),
          const SizedBox(height: 14),
          const Text('شوف بريدك',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(
            verifyIntroText(
              status: _status,
              email: widget.email,
              error: _sendError,
            ),
            style: const TextStyle(fontSize: 14.5, height: 1.6),
          ),
          const SizedBox(height: 18),
          if (_notice != null)
            Text(_notice!,
                style: const TextStyle(color: Colors.green, fontSize: 13.5)),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: const TextStyle(color: Colors.red, fontSize: 13.5)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : _check,
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.text),
                  )
                : const Text('تحققت من البريد'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy ? null : _resend,
            child: Text(_status == VerifySendStatus.failed
                ? 'ابعت الرسالة تاني'
                : 'إعادة إرسال رسالة التأكيد'),
          ),
        ],
      ),
    );
  }
}
