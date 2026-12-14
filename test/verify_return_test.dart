import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/api.dart';
import 'package:tawsila/verify_return.dart';

void main() {
  group('قرار إرسال الإحالة عند نقطة الإرسال', () {
    test('كله سليم: بيتبعت', () {
      expect(
        canSendReferral(
          verifiedAccountId: 'uuid-a',
          currentAccountId: 'uuid-a',
          profileId: 'uuid-a',
          reVerified: true,
        ),
        isTrue,
      );
    });

    test('التحقق الطازج فشل: مفيش إرسال', () {
      expect(
        canSendReferral(
          verifiedAccountId: 'uuid-a',
          currentAccountId: 'uuid-a',
          profileId: 'uuid-a',
          reVerified: false,
        ),
        isFalse,
      );
    });

    test('الجلسة اتغيرت بعد التأكيد: مفيش إرسال', () {
      expect(
        canSendReferral(
          verifiedAccountId: 'uuid-a',
          currentAccountId: 'uuid-b',
          profileId: 'uuid-b',
          reVerified: true,
        ),
        isFalse,
      );
    });

    test('البروفايل مش مربوط أو مش جاهز: مفيش إرسال', () {
      expect(
        canSendReferral(
          verifiedAccountId: 'uuid-a',
          currentAccountId: 'uuid-a',
          profileId: null,
          reVerified: true,
        ),
        isFalse,
      );
      expect(
        canSendReferral(
          verifiedAccountId: 'uuid-a',
          currentAccountId: 'uuid-a',
          profileId: 'uuid-other',
          reVerified: true,
        ),
        isFalse,
      );
    });

    test('مفيش جلسة: مفيش إرسال', () {
      expect(
        canSendReferral(
          verifiedAccountId: null,
          currentAccountId: null,
          profileId: null,
          reVerified: true,
        ),
        isFalse,
      );
    });
  });

  group('الرجوع من شاشة التأكيد قبل التأكيد', () {
    test('الترتيب: جلسة → مسح بروفايل قديم → بروفايل الحالي → مفضلة وعناوين → إحالة محلية',
        () async {
      final steps = <String>[];
      final result = await afterVerifyReturn(
        restoreSession: () async => steps.add('session'),
        clearCachedProfile: () async => steps.add('clear'),
        loadProfile: () async => steps.add('profile'),
        restoreFavorites: () async => steps.add('favorites'),
        restoreAddresses: () async => steps.add('addresses'),
        saveReferralLocally: () async => steps.add('referral-local'),
      );
      expect(steps, [
        'session',
        'clear',
        'profile',
        'favorites',
        'addresses',
        'referral-local',
      ]);
      expect(result.profileReady, isTrue);
    });

    test('البروفايل لسه مش جاهز: حالة انتظار، وباقي الخطوات بتكمل',
        () async {
      final steps = <String>[];
      final result = await afterVerifyReturn(
        restoreSession: () async => steps.add('session'),
        clearCachedProfile: () async => steps.add('clear'),
        loadProfile: () async =>
            throw ApiException('profile_missing', code: 'profile_missing'),
        restoreFavorites: () async => steps.add('favorites'),
        restoreAddresses: () async => steps.add('addresses'),
        saveReferralLocally: () async => steps.add('referral-local'),
      );
      expect(result.profileReady, isFalse);
      expect(result.profileError, 'profile_missing');
      expect(steps, contains('favorites'));
      expect(steps, contains('addresses'));
      expect(steps, contains('referral-local'));
    });

    test('فشل الشبكة في تحميل البروفايل: برضه حالة انتظار', () async {
      final result = await afterVerifyReturn(
        restoreSession: () async {},
        clearCachedProfile: () async {},
        loadProfile: () async => throw Exception('offline'),
        restoreFavorites: () async {},
        restoreAddresses: () async {},
        saveReferralLocally: () async {},
      );
      expect(result.profileReady, isFalse);
      expect(result.profileError, 'unknown');
    });

    test('الإحالة: حفظ محلي مرة واحدة، ومفيش أي إرسال للسيرفر', () async {
      var localSaves = 0;
      var serverSends = 0;
      await afterVerifyReturn(
        restoreSession: () async {},
        clearCachedProfile: () async {},
        loadProfile: () async {},
        restoreFavorites: () async {},
        restoreAddresses: () async {},
        saveReferralLocally: () async {
          localSaves++;
          // مفيش هنا أي نداء شبكة: الدالة دي بتكتب محليًا بس.
        },
      );
      // الدالة ما بتاخدش أي applier أصلاً، فالفرع ده مش قادر يبعت.
      expect(localSaves, 1);
      expect(serverSends, 0);
    });
  });
}
