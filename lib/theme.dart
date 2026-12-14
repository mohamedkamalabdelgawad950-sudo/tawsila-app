import 'package:flutter/material.dart';

/// توكنز التصميم — ألوان ومقاسات وظلال وأنماط نص.
/// مفيش أي منطق هنا: الملف ده بيتقرأ بس.
class AppColors {
  const AppColors._();

  static const primary = Color(0xFFFF6B00);
  static const primaryPressed = Color(0xFFE55F00);
  static const primarySoft = Color(0xFFFFF1E5);

  /// برتقالي مقروء كنص/أيقونة على خلفية فاتحة (٥.١٨:١ على الأبيض).
  static const primaryInk = Color(0xFFC2410C);
  static const background = Color(0xFFF7F7F9);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF14161A);
  static const textMuted = Color(0xFF6B7280);
  static const line = Color(0xFFEDEFF2);
  static const success = Color(0xFF12855B);
  static const danger = Color(0xFFD93A3A);
}

class AppSpace {
  const AppSpace._();

  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x6 = 24.0;
  static const x8 = 32.0;

  /// هامش الصفحة، واحد على كل الشاشات.
  static const page = x4;
  static const cardGap = x3;
  static const sectionGap = x6;
}

class AppRadius {
  const AppRadius._();

  static const card = 16.0;
  static const inner = 12.0;
  static const pill = 999.0;
}

/// درجتين ظل بس: الكروت، والأشرطة اللي بتطفو فوق المحتوى.
class AppElevation {
  const AppElevation._();

  static const card = [
    BoxShadow(color: Color(0x0F101828), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x14101828), blurRadius: 6, offset: Offset(0, 2)),
  ];

  static const bar = [
    BoxShadow(color: Color(0x14101828), blurRadius: 12, offset: Offset(0, -2)),
  ];

  static const cardBorder = Border.fromBorderSide(
    BorderSide(color: AppColors.line, width: 1),
  );
}

class AppText {
  const AppText._();

  static const family = 'Cairo';

  static const screenTitle = TextStyle(
      fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.3);
  static const sectionTitle = TextStyle(
      fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.3);
  static const itemTitle = TextStyle(
      fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.4);
  static const body = TextStyle(
      fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.text, height: 1.47);
  static const bodyMuted = TextStyle(
      fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.textMuted, height: 1.47);
  static const caption = TextStyle(
      fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.textMuted, height: 1.5);
  static const captionStrong = TextStyle(
      fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.5);
  static const price = TextStyle(
      fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.2);
  static const priceUnit = TextStyle(
      fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.textMuted, height: 1.2);
  static const onPrimary = TextStyle(
      fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.2);
}

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: AppText.family,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      surface: AppColors.surface,
      error: AppColors.danger,
    ),
    textTheme: const TextTheme(
      titleLarge: AppText.screenTitle,
      titleMedium: AppText.sectionTitle,
      titleSmall: AppText.itemTitle,
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      bodySmall: AppText.caption,
      labelLarge: AppText.onPrimary,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.text,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        textStyle: AppText.onPrimary,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.line),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        textStyle: AppText.itemTitle,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.text,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: AppText.family,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.x4, vertical: AppSpace.x3),
      hintStyle: AppText.bodyMuted,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.inner),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.inner),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.inner),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),
  );
}

/// بيغمّق نص الأزرار المليانة وشريط العنوان للشاشة اللي جواه بس.
/// مش بيلمس أي شاشة تانية ومش بيغيّر الثيم العام.
class A11yScope extends StatelessWidget {
  final Widget child;

  const A11yScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final appBar = base.appBarTheme;
    return Theme(
      data: base.copyWith(
        appBarTheme: appBar.copyWith(
          foregroundColor: AppColors.text,
          iconTheme: const IconThemeData(color: AppColors.text),
          titleTextStyle: (appBar.titleTextStyle ??
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))
              .copyWith(color: AppColors.text),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: (base.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
            foregroundColor: const WidgetStatePropertyAll(AppColors.text),
          ),
        ),
      ),
      child: child,
    );
  }
}
