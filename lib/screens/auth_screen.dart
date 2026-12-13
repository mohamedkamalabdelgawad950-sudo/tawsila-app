import 'dart:async';

import 'package:flutter/material.dart';
import '../api.dart';
import '../models/addresses.dart';
import '../models/favorites.dart';

class AuthScreen extends StatefulWidget {
  /// رقم الموبايل اللي العميل كتبه في صفحة الطلب، عشان ميكتبهوش تاني.
  final String initialPhone;

  const AuthScreen({super.key, this.initialPhone = ''});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();

  bool _signup = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _phone.text = widget.initialPhone;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _pass.dispose();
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
      _busy = true;
    });

    try {
      if (_signup) {
        await Api.instance.signUp(
          name: name,
          phone: phone!,
          email: email,
          password: pass,
        );
      } else {
        await Api.instance.signIn(email, pass);
      }
      if (!mounted) return;
      // مفضلة وعناوين الحساب اللي دخل دلوقتي، ومزامنتهم في الخلفية.
      await Favorites.instance.restore();
      await Addresses.instance.restore();
      unawaited(Favorites.instance.syncWithAccount());
      unawaited(Addresses.instance.syncWithAccount());
      if (!mounted) return;
      Navigator.pop(context, true);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_signup ? 'حساب جديد' : 'تسجيل الدخول'),
        backgroundColor: _orange,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 8),
          const Text('🛵', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 8),
          Text(
            _signup ? 'اعمل حساب جديد وابدأ تطلب.' : 'سجّل دخولك عشان تقدر تطلب.',
            style: const TextStyle(fontSize: 15, color: Colors.black54),
          ),
          const SizedBox(height: 20),
          if (_signup) ...[
            _label('الاسم'),
            TextField(
              controller: _name,
              textInputAction: TextInputAction.next,
              decoration: _decoration('اسمك'),
            ),
            const SizedBox(height: 14),
            _label('رقم الموبايل'),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              decoration: _decoration('01xxxxxxxxx'),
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
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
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
                      }),
              child: Text(
                _signup ? 'عندك حساب بالفعل؟ سجّل دخول' : 'مفيش حساب؟ اعمل حساب',
                style: const TextStyle(color: _orange),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(fontSize: 13, color: Colors.black54)),
      );

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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
