import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../auth_verify.dart';
import '../theme.dart';
import 'verify_email_screen.dart';
import '../models/addresses.dart';
import '../models/favorites.dart';
import '../referral.dart';
import 'addresses_screen.dart';
import 'complaints_screen.dart';
import '../start_gate.dart';
import 'widgets/referral_card.dart';

/// إصدار التطبيق اللي بيظهر في الإعدادات (مطابق لـpubspec: 1.0.0+1).
const String kAppVersion = '1.0.0 (1)';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  /// كود إحالة العميل. null معناها إن الخدمة لسه مش متفعّلة على السيرفر.
  String? _referralCode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final profile = await Api.instance.loadProfile();
      final referralCode = await Referral.myCode();
      if (!mounted) return;
      setState(() {
        _name.text = profile.fullName;
        _phone.text = profile.phone;
        _referralCode = referralCode;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = arabicError(e);
      });
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    if (name.isEmpty) {
      _snack('اكتب اسمك الأول.');
      return;
    }
    if (phone.isNotEmpty &&
        phone.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
      _snack('رقم الموبايل مش صحيح. اكتبه بالأرقام.');
      return;
    }
    // بوابة التأكيد: قبل أي تعديل على البروفايل.
    final verifyGate = await AuthVerify.gate();
    if (!mounted) return;
    if (verifyGate == VerifyGate.unknown) {
      _snack('مش عارفين نتأكد إن بريدك اتأكد دلوقتي. اتأكد من النت وجرب تاني.');
      return;
    }
    if (verifyGate == VerifyGate.unverified) {
      final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => VerifyEmailScreen(
            email: Api.instance.email ?? '',
            fromGate: true,
          ),
        ),
      );
      if (!mounted) return;
      if (verified == true) {
        _snack('بريدك اتأكد. اضغط حفظ تاني عشان نحفظ التغيير.');
      }
      return;
    }

    setState(() => _saving = true);
    try {
      await Api.instance.saveProfile(fullName: name, phone: phone);
      if (!mounted) return;
      _snack('تم حفظ بياناتك.');
    } catch (e) {
      if (!mounted) return;
      _snack(arabicError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('متأكد إنك عايز تسجل خروج؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('خروج', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    // تغيير جلسة فعلي: الكاش بيتشال ورقم الجيل بيزيد.
    AuthVerify.invalidateSession();
    await Api.instance.signOut();
    // بعد الخروج بنرجع لمفضلة الضيف، عشان مفضلة الحساب اللي خرج ما تفضلش معروضة.
    await Favorites.instance.restore();
    if (!mounted) return;
    // بنرجع للبوابة: بعد الخروج مفيش جلسة، فهي بتعرض تسجيل الدخول،
    // ولما يدخل تاني بتفتح الرئيسية بدل ما نقفل آخر صفحة في الستاك.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => StartGate()),
      (route) => false,
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Theme(
        data: buildAppTheme(),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('حسابي'),
            backgroundColor: const Color(0xFFFF6B00),
            foregroundColor: AppColors.text,
            centerTitle: true,
          ),
          body: _body(),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.person_off_outlined,
                size: 48,
                color: Colors.grey,
              ),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('جرب تاني')),
            ],
          ),
        ),
      );
    }

    final email = Api.instance.email ?? '';
    final initial = _name.text.trim().isEmpty ? '؟' : _name.text.trim()[0];

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.page,
        AppSpace.page,
        AppSpace.x8,
      ),
      children: [
        Center(
          child: Column(
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: const Color(0xFFFFF1E5),
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFFF6B00),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _name.text.trim().isEmpty ? 'عميل توصيلة' : _name.text.trim(),
                style: AppText.screenTitle,
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: const Text(
                  'حساب عميل',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFFFF6B00),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('بياناتك', style: AppText.sectionTitle),
                const SizedBox(height: 14),
                TextField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'الاسم',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                KeyboardActions.done(
                  enabled: defaultTargetPlatform == TargetPlatform.iOS,
                  child: TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'رقم الموبايل',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.text,
                            ),
                          )
                        : const Text('حفظ التعديلات'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_referralCode != null) ReferralCard(code: _referralCode!),
        if (_referralCode != null) const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'الإعدادات',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.alternate_email),
                title: const Text('البريد الإلكتروني'),
                subtitle: Text(email.isEmpty ? '—' : email),
              ),
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: const Text('العناوين المحفوظة'),
                subtitle: ListenableBuilder(
                  listenable: Addresses.instance,
                  builder: (context, _) {
                    final count = Addresses.instance.count;
                    return Text(
                      count == 0
                          ? 'احفظ عنوانك واختاره بضغطة وقت الطلب'
                          : '$count عنوان محفوظ',
                    );
                  },
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddressesScreen()),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.report_problem_outlined),
                title: const Text('الشكاوى'),
                subtitle: const Text('شكوى على طلب، ومتابعة رد المتجر'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ComplaintsScreen()),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('إصدار التطبيق'),
                subtitle: const Text(kAppVersion),
              ),
              const ListTile(
                leading: Icon(Icons.delivery_dining),
                title: Text('عن التطبيق'),
                subtitle: Text(
                  'توصيلة: بتختار متجر، تطلب أكل، والمندوب يوصّله لعنوانك.',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text(
                  'تسجيل الخروج',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: _logout,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
