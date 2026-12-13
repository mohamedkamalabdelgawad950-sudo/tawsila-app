import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawsila/referral.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('تنضيف كود الإحالة', () {
    test('بيشيل المسافات والرموز ويكبر الحروف', () {
      expect(Referral.normalize(' a1b2-c3d4 '), 'A1B2C3D4');
      expect(Referral.normalize('abcd'), 'ABCD');
    });

    test('الطول المسموح', () {
      expect(Referral.isValid('abc'), isFalse);
      expect(Referral.isValid('abcd'), isTrue);
      expect(Referral.isValid('A1B2C3D4'), isTrue);
      expect(Referral.isValid('A1B2C3D4E5F6G7'), isFalse);
      expect(Referral.isValid('  '), isFalse);
    });
  });

  group('الحفظ مشروط بتسجيل جديد', () {
    test('تسجيل جديد بإشارة موثوقة: بيتحفظ مربوط بالـuid', () async {
      final saved = await Referral.rememberForNewSignup(
        code: ' ab-cd12 ',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-new',
      );
      expect(saved, isTrue);
      final pending = await Referral.pending();
      expect(pending!.code, 'ABCD12');
      expect(pending.userId, 'uid-new');
    });

    test('حساب موجود بنفس الإيميل: مفيش حفظ خالص', () async {
      final saved = await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: false,
        signalKnown: true,
        userId: 'uid-existing',
      );
      expect(saved, isFalse);
      expect(await Referral.pending(), isNull);
    });

    test('إشارة غير موثوقة: مفيش حفظ خالص', () async {
      final saved = await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: true,
        signalKnown: false,
        userId: 'uid-1',
      );
      expect(saved, isFalse);
      expect(await Referral.pending(), isNull);
    });

    test('من غير uid: مفيش حفظ', () async {
      final saved = await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: true,
        signalKnown: true,
        userId: null,
      );
      expect(saved, isFalse);
      expect(await Referral.pending(), isNull);
    });

    test('كود فاضي: مفيش حفظ', () async {
      final saved = await Referral.rememberForNewSignup(
        code: '   ',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-1',
      );
      expect(saved, isFalse);
      expect(await Referral.pending(), isNull);
    });
  });

  group('تطبيق الكود', () {
    test('تسجيل فاشل بإيميل موجود ثم دخول عادي بنفس الإيميل: مفيش نداء',
        () async {
      // Supabase رد بإن الحساب موجود (identities فاضية)، فمفيش كود اتحفظ.
      final saved = await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: false,
        signalKnown: true,
        userId: 'uid-existing',
      );
      expect(saved, isFalse);

      // بعدين العميل دخل عادي بنفس الإيميل.
      final calls = <String>[];
      final applied = await Referral.applyPending(
        sessionUserId: 'uid-existing',
        applier: (code) async {
          calls.add(code);
          return {'ok': true};
        },
      );

      expect(applied, isFalse);
      expect(calls, isEmpty);
      expect(await Referral.pending(), isNull);
    });

    test('تسجيل ناجح ثم إعادة فتح التطبيق: بيتطبق مرة واحدة بس', () async {
      await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-new',
      );

      final calls = <String>[];
      Future<Map<String, dynamic>> apply(String code) async {
        calls.add(code);
        return {'ok': true, 'referrer': 'uid-referrer'};
      }

      final first = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: apply,
      );
      expect(first, isTrue);
      expect(calls, ['ABCD12']);
      expect(await Referral.pending(), isNull);

      // إعادة فتح التطبيق أو دخول تاني: مفيش نداء جديد.
      final second = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: apply,
      );
      expect(second, isFalse);
      expect(calls, ['ABCD12']);
    });

    test('حساب تاني داخل: مفيش تطبيق والكود بيفضل لصاحبه', () async {
      await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-new',
      );

      final calls = <String>[];
      final applied = await Referral.applyPending(
        sessionUserId: 'uid-other',
        applier: (code) async {
          calls.add(code);
          return {'ok': true};
        },
      );

      expect(applied, isFalse);
      expect(calls, isEmpty);
      expect((await Referral.pending())?.userId, 'uid-new');
    });

    test('إعادة المحاولة بعد انقطاع: نفس الحساب يطبق لما ينجح', () async {
      await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-new',
      );

      var calls = 0;
      final failed = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: (code) async {
          calls++;
          throw Exception('offline');
        },
      );
      expect(failed, isFalse);
      expect(await Referral.pending(), isNotNull);

      final ok = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: (code) async {
          calls++;
          return {'ok': true};
        },
      );
      expect(ok, isTrue);
      expect(calls, 2);
      expect(await Referral.pending(), isNull);
    });

    test('كود غلط بيفضل محفوظ، وalready_referred بيتشال', () async {
      await Referral.rememberForNewSignup(
        code: 'BAD999',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-new',
      );
      final unknown = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: (code) async => {'ok': false, 'reason': 'unknown_code'},
      );
      expect(unknown, isFalse);
      expect(await Referral.pending(), isNotNull);

      final already = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: (code) async => {'ok': false, 'reason': 'already_referred'},
      );
      expect(already, isTrue);
      expect(await Referral.pending(), isNull);
    });

    test('مفيش جلسة: مفيش تطبيق ومفيش نداء', () async {
      await Referral.rememberForNewSignup(
        code: 'ABCD12',
        isNewUser: true,
        signalKnown: true,
        userId: 'uid-new',
      );
      var calls = 0;
      final applied = await Referral.applyPending(
        sessionUserId: '',
        applier: (code) async {
          calls++;
          return {'ok': true};
        },
      );
      expect(applied, isFalse);
      expect(calls, 0);
      expect(await Referral.pending(), isNotNull);
    });

    test('الكود القديم (أكتر من أسبوع) بيتشال ومش بيتطبق', () async {
      SharedPreferences.setMockInitialValues({
        'td_referral_pending': jsonEncode({
          'code': 'ABCD12',
          'user_id': 'uid-new',
          'at': DateTime.now()
              .subtract(const Duration(days: 8))
              .toIso8601String(),
        }),
      });

      var calls = 0;
      final applied = await Referral.applyPending(
        sessionUserId: 'uid-new',
        applier: (code) async {
          calls++;
          return {'ok': true};
        },
      );
      expect(applied, isFalse);
      expect(calls, 0);
      expect(await Referral.pending(), isNull);
    });
  });

  test('نص مشاركة الكود فيه الكود واللينك', () {
    final message = Referral.shareMessage(code: 'A1B2C3D4');
    expect(message, contains('A1B2C3D4'));
    expect(message, contains('tawsila-app'));
  });
}
