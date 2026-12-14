import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawsila/auth_verify.dart';

void session({
  required String userId,
  required String token,
  bool firebase = true,
}) {
  SharedPreferences.setMockInitialValues({
    if (firebase) 'td_fb_session': true,
    'td_session': jsonEncode({
      'access_token': token,
      'user_id': userId,
      'email': '$userId@example.com',
    }),
  });
}

/// بيكتب الجلسة على المخزن الحالي (بعد ما التطبيق بدأ، من غير reset).
Future<void> sessionNow({
  required String userId,
  required String token,
  bool firebase = true,
}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
      'td_session',
      jsonEncode({
        'access_token': token,
        'user_id': userId,
        'email': '$userId@example.com',
      }));
  await prefs.setBool('td_fb_session', firebase);
}

String verifiedBody(bool verified) => jsonEncode({
      'users': [
        {'localId': 'fb-uid', 'emailVerified': verified}
      ]
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => AuthVerify.debugResetCache());

  tearDown(() {
    AuthVerify.debugTransport = null;
    AuthVerify.debugNow = DateTime.now;
    AuthVerify.debugResetCache();
  });

  group('نداء إرسال رسالة التأكيد', () {
    test('العنوان والنوع من فايربيز', () {
      final r = AuthVerify.sendRequestFor('TOKEN');
      expect(r.method, 'POST');
      expect(r.url.toString(),
          'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=AIzaSyBC2-P18MTM9N1UkOb2IGNOEasKEi_2-TY');
      final body = jsonDecode(r.body) as Map;
      expect(body['requestType'], 'VERIFY_EMAIL');
      expect(body['idToken'], 'TOKEN');
    });
  });

  group('نداء سؤال حالة التأكيد', () {
    test('lookup بالتوكن', () {
      final r = AuthVerify.lookupRequestFor('TOKEN');
      expect(r.method, 'POST');
      expect(r.url.toString(),
          'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=AIzaSyBC2-P18MTM9N1UkOb2IGNOEasKEi_2-TY');
      expect((jsonDecode(r.body) as Map)['idToken'], 'TOKEN');
    });
  });

  group('كاش ٦٠ ثانية في الذاكرة', () {
    test('نتيجة متأكد بتتكاش، ومفيش نداء تاني في المدة', () async {
      session(userId: 'uuid-a', token: 'token-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 1);
    });

    test('بعد ٦٠ ثانية الكاش بيبطل', () async {
      session(userId: 'uuid-a', token: 'token-a');
      final start = DateTime(2026, 12, 14, 2, 0, 0);
      var now = start;
      AuthVerify.debugNow = () => now;
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      now = start.add(const Duration(seconds: 59));
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 1);
      now = start.add(const Duration(seconds: 61));
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);
      AuthVerify.debugNow = DateTime.now;
    });

    test('توكن مختلف = مفيش كاش', () async {
      session(userId: 'uuid-a', token: 'token-1');
      var calls = 0;
      String? seen;
      AuthVerify.debugTransport = (request) async {
        calls++;
        seen = (jsonDecode(request.body) as Map)['idToken'] as String?;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      await sessionNow(userId: 'uuid-a', token: 'token-2');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);
      expect(seen, 'token-2');
    });

    test('حساب مختلف = مفيش كاش', () async {
      session(userId: 'uuid-a', token: 't-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      await sessionNow(userId: 'uuid-b', token: 't-b');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);
    });

    test('فشل الاتصال = unknown وما بيتكاشش', () async {
      session(userId: 'uuid-a', token: 't');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        throw Exception('network');
      };
      expect(await AuthVerify.gate(), VerifyGate.unknown);
      expect(await AuthVerify.gate(), VerifyGate.unknown);
      expect(calls, 2); // مفيش كاش لفشل
    });

    test('خروج (مفيش جلسة) = unknown', () async {
      SharedPreferences.setMockInitialValues({'td_fb_session': true});
      expect(await AuthVerify.gate(), VerifyGate.unknown);
    });

    test('فايربيز قال مش متأكد = unverified وما بيتكاشش', () async {
      session(userId: 'uuid-a', token: 't');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(false));
      };
      expect(await AuthVerify.gate(), VerifyGate.unverified);
      expect(await AuthVerify.gate(), VerifyGate.unverified);
      expect(calls, 2);
    });

    test('كاش لحساب أ ثم تبديل ثم رجوع: نداء جديد', () async {
      session(userId: 'uuid-a', token: 'token-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 1);

      // حساب تاني: الكاش بيتمسح.
      await sessionNow(userId: 'uuid-b', token: 'token-b');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);

      // رجوع لحساب أ بنفس البصمة القديمة: لازم نداء جديد مش كاش قديم.
      await sessionNow(userId: 'uuid-a', token: 'token-a');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 3);
    });

    test('خروج ثم رجوع بنفس البصمة: نداء جديد', () async {
      session(userId: 'uuid-a', token: 'token-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 1);

      // خروج: مفيش توكن.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'td_session', jsonEncode({'access_token': '', 'user_id': 'uuid-a'}));
      expect(await AuthVerify.gate(), VerifyGate.unknown);

      // رجوع بنفس البصمة القديمة.
      await sessionNow(userId: 'uuid-a', token: 'token-a');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);
    });

    test('حساب سوبابيز قديم بيمسح الكاش', () async {
      session(userId: 'uuid-a', token: 'token-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      await sessionNow(userId: 'uuid-a', token: 'token-a', firebase: false);
      expect(await AuthVerify.gate(), VerifyGate.notRequired);
      // رجع فايربيز بنفس البصمة: نداء جديد.
      await sessionNow(userId: 'uuid-a', token: 'token-a');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);
    });

    test('خروج ثم رجوع بنفس الجلسة من غير أي فحص في النص = نداء جديد',
        () async {
      session(userId: 'uuid-a', token: 'token-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 1);

      // الخروج بينادي invalidateSession، وبعدها العميل رجع بنفس الجلسة
      // بالظبط — من غير أي بوابة في النص.
      AuthVerify.invalidateSession();
      await sessionNow(userId: 'uuid-a', token: 'token-a');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 2);
    });

    test('تبديل حساب من غير فحص في النص = نداء جديد', () async {
      session(userId: 'uuid-a', token: 'token-a');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);

      // دخول بحساب تاني بينادي invalidateSession في شاشة الدخول.
      AuthVerify.invalidateSession();
      await sessionNow(userId: 'uuid-b', token: 'token-b');
      expect(await AuthVerify.gate(), VerifyGate.verified);

      // ورجوع لحساب أ بنفس الجلسة القديمة.
      AuthVerify.invalidateSession();
      await sessionNow(userId: 'uuid-a', token: 'token-a');
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 3);
    });

    test('رقم الجيل بيزيد مع كل تغيير جلسة', () {
      final before = AuthVerify.sessionGeneration;
      AuthVerify.invalidateSession();
      AuthVerify.invalidateSession();
      expect(AuthVerify.sessionGeneration, before + 2);
    });

    test('تبديل جلسة أثناء الطلب: النتيجة بتترمي وما بتتكاشش', () async {
      session(userId: 'uuid-a', token: 'token-a');
      final completer = Completer<({int status, String body})>();
      final requestStarted = Completer<void>();
      AuthVerify.debugTransport = (_) {
        if (!requestStarted.isCompleted) requestStarted.complete();
        return completer.future;
      };

      final pending = AuthVerify.checkVerified();
      await requestStarted.future;
      // خروج ودخول رجعوا لنفس البصمة بالظبط، والطلب لسه في الطريق.
      AuthVerify.invalidateSession();
      await sessionNow(userId: 'uuid-a', token: 'token-a');
      completer.complete((status: 200, body: verifiedBody(true)));
      expect(await pending, isFalse);

      // الرد القديم ما عبّاش الكاش: البوابة بتسأل فايربيز من جديد.
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.gate(), VerifyGate.verified);
      expect(calls, 1);
    });

    test('حساب سوبابيز قديم = notRequired', () async {
      session(userId: 'uuid-old', token: 't', firebase: false);
      expect(await AuthVerify.gate(), VerifyGate.notRequired);
    });
  });

  group('نص الشاشة على حسب حالة الإرسال', () {
    test('اتبعتت: بيقول بعتنا', () {
      final text = verifyIntroText(
          status: VerifySendStatus.sent, email: 'a@b.c');
      expect(text, contains('بعتنا رسالة تأكيد'));
      expect(text, contains('a@b.c'));
    });

    test('فشلت: ما بيقولش بعتنا، وبيقول السبب', () {
      final text = verifyIntroText(
        status: VerifySendStatus.failed,
        email: 'a@b.c',
        error: 'النت واقف',
      );
      expect(text, isNot(contains('بعتنا رسالة')));
      expect(text, contains('معرفناش نبعت'));
      expect(text, contains('النت واقف'));
    });

    test('مش معروف (بوابة): بيقول الحقيقة من غير ادعاء', () {
      final text = verifyIntroText(
          status: VerifySendStatus.unknown, email: 'a@b.c');
      expect(text, isNot(contains('بعتنا رسالة')));
      expect(text, contains('محتاج تأكيد البريد'));
    });
  });

  group('البوابة', () {
    test('حساب سوبابيز قديم = مفيش بوابة', () async {
      session(userId: 'uuid-old', token: 't', firebase: false);
      expect(await AuthVerify.needsVerification(), isFalse);
    });

    test('فايربيز من غير معرّف حساب = غير متأكد (fail closed)', () async {
      SharedPreferences.setMockInitialValues({
        'td_fb_session': true,
        'td_session': jsonEncode({'access_token': 't', 'user_id': ''}),
      });
      expect(await AuthVerify.needsVerification(), isTrue);
    });

    test('فايربيز من غير توكن = غير متأكد (fail closed)', () async {
      SharedPreferences.setMockInitialValues({
        'td_fb_session': true,
        'td_session': jsonEncode({'access_token': '', 'user_id': 'uuid-a'}),
      });
      expect(await AuthVerify.needsVerification(), isTrue);
    });

    test('السؤال فشل = غير متأكد (fail closed)', () async {
      session(userId: 'uuid-a', token: 't');
      AuthVerify.debugTransport = (_) async => throw Exception('network');
      expect(await AuthVerify.needsVerification(), isTrue);
    });

    test('فايربيز قال مش متأكد = بوابة مفتوحة', () async {
      session(userId: 'uuid-a', token: 't');
      AuthVerify.debugTransport = (_) async => (status: 200, body: verifiedBody(false));
      expect(await AuthVerify.needsVerification(), isTrue);
    });

    test('فايربيز قال متأكد = مفيش بوابة', () async {
      session(userId: 'uuid-a', token: 't');
      AuthVerify.debugTransport =
          (_) async => (status: 200, body: verifiedBody(true));
      expect(await AuthVerify.needsVerification(), isFalse);
    });

    test('نتيجة متأكد بتتكاش ٦٠ ثانية (مش كل بوابة نداء)', () async {
      session(userId: 'uuid-a', token: 't');
      var calls = 0;
      AuthVerify.debugTransport = (_) async {
        calls++;
        return (status: 200, body: verifiedBody(true));
      };
      expect(await AuthVerify.needsVerification(), isFalse);
      expect(await AuthVerify.needsVerification(), isFalse);
      expect(calls, 1);
    });

    test('نفس الحساب بتوكن مختلف: الحالة بتتأكد من التوكن الحالي', () async {
      session(userId: 'uuid-a', token: 'token-1');
      AuthVerify.debugTransport =
          (_) async => (status: 200, body: verifiedBody(true));
      expect(await AuthVerify.needsVerification(), isFalse);

      // نفس المعرّف بس توكن تاني (جلسة جديدة/بعد الخروج).
      await sessionNow(userId: 'uuid-a', token: 'token-2');
      String? seenToken;
      AuthVerify.debugTransport = (request) async {
        seenToken = (jsonDecode(request.body) as Map)['idToken'] as String?;
        return (status: 200, body: verifiedBody(false));
      };
      expect(await AuthVerify.needsVerification(), isTrue);
      expect(seenToken, 'token-2');
    });
  });

  group('عزل الحسابات', () {
    test('تبديل الحساب أثناء انتظار الرد: النتيجة بتترمي', () async {
      session(userId: 'uuid-a', token: 'token-a');
      final completer = Completer<({int status, String body})>();
      final requestStarted = Completer<void>();
      AuthVerify.debugTransport = (_) {
        if (!requestStarted.isCompleted) requestStarted.complete();
        return completer.future;
      };

      final pending = AuthVerify.checkVerified();
      // نستنى النداء يبدأ (يعني البصمة اتقرأت) قبل ما نغيّر الجلسة.
      await requestStarted.future;
      // العميل سجل خروج ودخل بحساب تاني قبل ما الرد يوصل.
      await sessionNow(userId: 'uuid-b', token: 'token-b');
      completer.complete((status: 200, body: verifiedBody(true)));
      expect(await pending, isFalse);

      // الحساب الجديد لسه محتاج تأكيد: الرد القديم ما علّمش حد.
      AuthVerify.debugTransport =
          (_) async => (status: 200, body: verifiedBody(false));
      expect(await AuthVerify.needsVerification(), isTrue);
    });

    test('نفس الحساب بتوكن جديد أثناء الانتظار: النتيجة بتترمي', () async {
      session(userId: 'uuid-a', token: 'token-old');
      final completer = Completer<({int status, String body})>();
      final requestStarted = Completer<void>();
      AuthVerify.debugTransport = (_) {
        if (!requestStarted.isCompleted) requestStarted.complete();
        return completer.future;
      };

      final pending = AuthVerify.checkVerified();
      await requestStarted.future;
      await sessionNow(userId: 'uuid-a', token: 'token-new');
      completer.complete((status: 200, body: verifiedBody(true)));
      expect(await pending, isFalse);
    });

    test('تبديل الحساب بعد التأكيد: البوابة بترجع للحساب الجديد', () async {
      session(userId: 'uuid-a', token: 't-a');
      AuthVerify.debugTransport = (_) async => (status: 200, body: verifiedBody(true));
      expect(await AuthVerify.needsVerification(), isFalse);

      await sessionNow(userId: 'uuid-b', token: 't-b');
      AuthVerify.debugTransport = (_) async => (status: 200, body: verifiedBody(false));
      expect(await AuthVerify.needsVerification(), isTrue);
    });

    test('الإرسال بيستخدم توكن الجلسة الحالية', () async {
      session(userId: 'uuid-a', token: 'token-a');
      String? seen;
      AuthVerify.debugTransport = (request) async {
        seen = (jsonDecode(request.body) as Map)['idToken'] as String?;
        return (status: 200, body: '{}');
      };
      await AuthVerify.sendVerificationEmail();
      expect(seen, 'token-a');
    });

    test('من غير جلسة: الإرسال بيرفض', () async {
      SharedPreferences.setMockInitialValues({});
      expect(AuthVerify.sendVerificationEmail(), throwsA(isA<Exception>()));
    });

    test('رسالة فايربيز بتتحول لعربي', () async {
      session(userId: 'uuid-a', token: 't');
      AuthVerify.debugTransport = (_) async => (
            status: 400,
            body: jsonEncode({
              'error': {'message': 'TOO_MANY_ATTEMPTS_TRY_LATER'}
            })
          );
      expect(
        () => AuthVerify.sendVerificationEmail(),
        throwsA(predicate((e) => e.toString().contains('رسايل كتير'))),
      );
    });
  });
}
