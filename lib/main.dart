import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'api.dart';
import 'auth_extra.dart';
import 'models/addresses.dart';
import 'models/cart.dart';
import 'models/favorites.dart';
import 'start_gate.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // لو رجع من لينك تأكيد الإيميل أو من جوجل، العنوان فيه توكنات بنعمل بيها
  // الجلسة قبل أي حاجة.
  try {
    final google = await AuthExtra.completeFirebaseGoogleRedirect();
    if (!google && await AuthExtra.handleRedirect()) {
      await AuthExtra.finishRedirect();
    }
  } catch (e) {
    // تحويل جوجل رجع من غير نتيجة: بنقول للعميل بدل ما الشاشة تفضل على
    // اللودر، وبنسجّل السبب في الكونسول.
    debugPrint('google redirect failed: $e');
    AuthExtra.startupError =
        'الدخول بجوجل مش شغال دلوقتي. جرّب تاني بعد شوية، أو كمّل بالإيميل وكلمة السر.';
  }
  // لو الجلسة فايربيز وقربت تنتهي بنجددها قبل ما أي شاشة تقرا منها.
  try {
    await AuthExtra.refreshIfNeeded();
  } catch (_) {}
  await Api.instance.restore();
  // توكن فايربيز ساعة واحدة، فبنجدده طول ما التطبيق مفتوح.
  AuthExtra.startKeepAlive();
  await Cart.instance.restore();
  await Favorites.instance.restore();
  await Addresses.instance.restore();
  // مزامنة العناوين مع الحساب في الخلفية لو العميل مسجل دخول.
  unawaited(Addresses.instance.syncWithAccount());
  runApp(const TawsilaApp());
}

class TawsilaApp extends StatelessWidget {
  const TawsilaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'توصيلة',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF6B00),
          primary: const Color(0xFFFF6B00),
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F7F9),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFF6B00),
            foregroundColor: AppColors.text,
            minimumSize: const Size.fromHeight(52),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      // أول شاشة بتحسب لوحدها: تسجيل دخول لو مفيش جلسة، والرئيسية لو فيه.
      home: const StartGate(),
    );
  }
}
