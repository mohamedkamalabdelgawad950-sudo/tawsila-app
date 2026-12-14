import 'package:flutter/material.dart';

import 'api.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';

/// القرار كله في سطر واحد: هل التطبيق يفتح على تسجيل الدخول قبل أي تصفح؟
///
/// لو رجعتها false، التطبيق بيرجع يفتح على الرئيسية ويتصفح من غير حساب
/// زي الأول، ومفيش حاجة تانية محتاجة تتغير.
const bool requireSignInOnLaunch = true;

/// أول شاشة في التطبيق.
///
/// فيه جلسة؟ الرئيسية على طول. مفيش جلسة؟ شاشة تسجيل الدخول، ومفيش أي
/// تصفح قبلها. الشاشة دي هي المكان الوحيد اللي بياخد القرار ده.
class StartGate extends StatefulWidget {
  const StartGate({super.key});

  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  late bool _signedIn = Api.instance.isLoggedIn;

  @override
  Widget build(BuildContext context) {
    if (!requireSignInOnLaunch || _signedIn) {
      return const HomeScreen();
    }
    return AuthScreen(
      onSignedIn: () {
        if (!mounted) return;
        setState(() => _signedIn = true);
      },
    );
  }
}
