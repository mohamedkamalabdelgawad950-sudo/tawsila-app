import 'package:flutter/material.dart';

/// على الموبايل مفيش زر جوجل من هنا، فبنرجع زر عادي بيكمّل بالمسار القديم
/// (اللي بيقول للعميل إن الدخول بجوجل شغال من نسخة المتصفح).
Widget googleSignInWidget({
  required bool enabled,
  required Future<void> Function(String tokensJson) onTokens,
  required void Function(String message) onError,
  required VoidCallback onUnavailable,
}) {
  return OutlinedButton(
    onPressed: enabled ? onUnavailable : null,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      backgroundColor: Colors.white,
      side: BorderSide(color: Colors.grey.shade300),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'G',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: Color(0xFF4285F4),
          ),
        ),
        SizedBox(width: 8),
        Text(
          'الدخول بجوجل',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

/// على الموبايل مفيش نافذة جوجل من هنا، فبنرجع نص فاضي عشان الشاشة
/// تكمل بالطريقة القديمة.
Future<String> googleFirebaseTokens() async => '';

/// على الموبايل مفيش تحويل راجع من جوجل.
Future<String> googleRedirectTokens() async => '';

/// على الموبايل مفيش SDK فايربيز في المتصفح، فمفيش توكن جديد.
Future<String> googleIdToken() async => '';
