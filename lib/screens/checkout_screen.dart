import 'package:flutter/foundation.dart' show kIsWeb;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../first_order.dart';
import '../schedule.dart';
import '../auth_verify.dart';
import '../theme.dart';
import 'verify_email_screen.dart';
import '../delivery.dart';
import '../location.dart';
import '../models/cart.dart';
import '../models/addresses.dart';
import 'auth_screen.dart';
import 'confirm_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const Color _orange = Color(0xFFFF6B00);
  static const String _addressKey = 'td_address';

  final TextEditingController _address = TextEditingController();
  final TextEditingController _phone = TextEditingController();

  bool _busy = false;
  String? _error;

  double? _lat;
  double? _lng;

  /// العنوان المحفوظ اللي العميل اختاره، عشان نعرف لو الموقع اتغير بعده.
  String? _selectedAddressId;

  /// النص المكتوب والدبوس مش من نفس المكان (نص عنوان محفوظ + دبوس الجهاز،
  /// أو عنوان محفوظ من غير دبوس). الطلب بيقف لحد ما العميل يختار واحد.
  bool _pinTextMismatch = false;

  /// العنوان المحفوظ اللي النص بتاعه هو المكتوب، عشان نقدر نرجّع دبوسه.
  String? _mismatchAddressId;

  /// سعر التوصيل اللي السيرفر رجّعه (أرخص مندوب متاح أو السعر القياسي).
  double? _quoteFee;

  /// معرّف ثابت لده الطلب: لو النت قطع والعميل دوس تاني، السيرفر بيرجّع
  /// نفس الطلب بدل ما يعمل طلب مكرر.
  final String _requestId =
      'co-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';

  /// الكوبون: الكود اللي العميل كتبه، والخصم اللي السيرفر رجّعه.
  final TextEditingController _coupon = TextEditingController();
  double _discount = 0;
  String? _couponApplied;
  String? _couponError;
  bool _couponBusy = false;
  String _quoteSource = '';
  bool _locating = false;

  /// عرض أول طلب من السيرفر، والخصم والإجمالي اللي السيرفر حسبهم بالسلة دي.
  /// الأرقام دي هي اللي بتتعرض وبتتبعت في الطلب، مش حساب محلي.
  FirstOrderOffer _offer = FirstOrderOffer.none;
  double _offerDiscount = 0;
  double? _quotedTotal;

  /// وقت التوصيل اللي العميل اختاره. null معناها «دلوقتي».
  DateTime? _requestedFor;

  /// شرائح الوقت المتاحة من مواعيد المتجر ووقت التحضير. فاضية معناها
  /// إن مفيش داتا كفاية، وساعتها بنعرض «دلوقتي» بس.
  List<DateTime> _slots = const [];
  String? _locationNote;

  /// المسافة بالكيلومتر بين العميل والمتجر، لو الاتنين معروفين.
  double? get _distance {
    final cart = Cart.instance;
    final lat = _lat;
    final lng = _lng;
    final storeLat = cart.storeLat;
    final storeLng = cart.storeLng;
    if (lat == null || lng == null || storeLat == null || storeLng == null) {
      return null;
    }
    return distanceKm(lat, lng, storeLat, storeLng);
  }

  /// نفس حساب السيرفر، للعرض قبل التأكيد. السيرفر هو اللي بيحسب الفاتورة النهائية.
  double get _deliveryFee {
    if (_quoteFee != null) return _quoteFee!;
    final km = _distance;
    if (km == null) return Cart.instance.deliveryFee;
    return deliveryFeeForDistance(km).toDouble();
  }

  /// أصناف السلة بالشكل اللي السيرفر مستنيه في quote_order و place_order.
  List<Map<String, dynamic>> get _itemsPayload => [
        for (final line in Cart.instance.lines)
          {
            if (line.id.isNotEmpty) 'id': line.id,
            'name': line.name,
            'qty': line.qty,
            if (line.variant != null) 'variant': line.variant,
            if (line.addons.isNotEmpty) 'addons': line.addons,
            if (line.noteLabel.isNotEmpty) 'note': line.noteLabel,
          },
      ];

  /// شرائح وقت التوصيل من بيانات المتجر: وقت التحضير ومواعيد الفتح.
  /// مبنخترعش مواعيد: لو المتجر مالوش مواعيد أو مالوش وقت تحضير، القائمة
  /// بتفضل فاضية والشاشة بتعرض «دلوقتي» بس.
  Future<void> _loadSchedule() async {
    final storeId = Cart.instance.storeId;
    if (storeId == null || storeId.isEmpty) return;
    final row = await Api.instance.storeSchedule(storeId);
    if (!mounted || row == null) return;
    final autoHours = row['auto_hours'] == true;
    setState(() {
      _slots = deliverySlots(
        now: DateTime.now(),
        deliveryMinMinutes: (row['delivery_min_minutes'] as num?)?.toInt(),
        // المواعيد بتحكم بس لما المتجر مفعّل المواعيد التلقائية، زي السيرفر.
        openTime: autoHours ? row['open_time'] as String? : null,
        closeTime: autoHours ? row['close_time'] as String? : null,
      );
      if (_requestedFor != null && !_slots.contains(_requestedFor)) {
        _requestedFor = null;
      }
    });
  }

  /// بنسأل السيرفر عن عرض أول طلب، ولو العميل مستحق بنسعّر السلة على
  /// السيرفر بـquote_order عشان الخصم يظهر في الإجمالي اللي بيتحسب فعلًا.
  ///
  /// لو مش مستحق، أو فيه كوبون متطبق، أو السيرفر رفض، مفيش أي حاجة بتتعرض
  /// ومفيش إجمالي مقتبس بيتبعت: الطلب بيكمل زي ما كان.
  Future<void> _loadOffer() async {
    final cart = Cart.instance;
    final storeId = cart.storeId;
    if (storeId == null || storeId.isEmpty) return;
    if (!Api.instance.isLoggedIn || cart.isEmpty) return;
    var offer = FirstOrderOffer.none;
    try {
      offer = await Api.instance.firstOrderOffer();
    } catch (_) {
      offer = FirstOrderOffer.none;
    }
    if (!mounted) return;
    if (!offer.showsFor(
        subtotal: cart.subtotal, couponApplied: _discount > 0)) {
      setState(() {
        _offer = offer;
        _offerDiscount = 0;
        _quotedTotal = null;
      });
      return;
    }
    try {
      final quote = await Api.instance.quoteOrder(
        storeId: storeId,
        items: _itemsPayload,
        lat: _lat,
        lng: _lng,
      );
      if (!mounted) return;
      final discount = (quote['discount_amount'] as num?)?.toDouble() ?? 0;
      setState(() {
        _offer = offer;
        _offerDiscount = discount;
        // بنبعت الإجمالي المقتبس بس لما السيرفر فعلاً خصم حاجة.
        _quotedTotal =
            discount > 0 ? (quote['total'] as num?)?.toDouble() : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _offer = offer;
        _offerDiscount = 0;
        _quotedTotal = null;
      });
    }
  }

  /// الفرق بين إجمالي السيرفر والحساب الظاهر: رسوم الخدمة لما بتكون على
  /// العميل. لو مفيش إجمالي مقتبس أو الفرق صفر، السطر مش بيظهر خالص.
  double get _serviceFee {
    final total = _quotedTotal;
    if (total == null) return 0;
    final shown = Cart.instance.subtotal +
        _deliveryFee -
        _offerDiscount -
        _discount;
    final diff = total - shown;
    return diff > 0.01 ? diff : 0;
  }

  /// بنسأل السيرفر عن سعر التوصيل الحقيقي (أرخص مندوب متاح أو القياسي).
  Future<void> _refreshQuote() async {
    final cart = Cart.instance;
    final storeId = cart.storeId;
    if (storeId == null || !Api.instance.isLoggedIn) return;
    try {
      final q = await Api.instance.quoteDeliveryFee(
        storeId: storeId,
        lat: _lat,
        lng: _lng,
      );
      if (!mounted) return;
      final fee = (q['fee'] as num?)?.toDouble();
      setState(() {
        _quoteFee = fee;
        _quoteSource = '${q['source'] ?? ''}';
      });
      // سعر التوصيل داخل في الإجمالي، فبنسعّر من جديد عشان الرقم اللي
      // العميل شايفه يفضل هو اللي هيتبعت.
      await _loadOffer();
    } catch (_) {
      // لو السؤال فشل، بنسيب الحساب المحلي لحد ما يجرب تاني.
    }
  }

  /// سطر واحد بيقول للعميل هو شايف أنهي سعر.
  String get _feeLine {
    switch (_quoteSource) {
      case 'driver':
        return 'السعر ده أرخص سعر مندوب متاح للمسافة دي.';
      case 'platform':
        return 'مفيش مندوب متاح دلوقتي، فالسعر ده هو السعر القياسي للتوصيل.';
      case 'store':
        return 'السعر ده رسوم التوصيل الثابتة للمتجر.';
      default:
        return '';
    }
  }

  @override
  void initState() {
    super.initState();
    _phone.text = Api.instance.profile?.phone ?? '';
    _loadAddress();
    _loadOffer();
    _loadSchedule();
    // بنطلب إذن الموقع أول ما صفحة الطلب تفتح، عشان رسوم التوصيل
    // تتحسب من مكانه الحقيقي من الأول.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // لو العميل عنده عنوان افتراضي متحفظ معاه مكان الدبوس، بنستخدمه هو
      // بدل ما نطلب موقع الجهاز على طول.
      final fallback = Addresses.instance.defaultAddress;
      if (fallback != null && fallback.hasLocation) return;
      _locate();
    });
  }

  Future<void> _loadAddress() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_addressKey) ?? '';
    if (!mounted) return;
    setState(() {
      if (saved.isNotEmpty) {
        _address.text = saved;
        return;
      }
      // لو مفيش عنوان محفوظ من آخر طلب، بنبدأ بعنوان العميل الافتراضي
      // ومعاه مكان الدبوس بتاعه.
      final fallback = Addresses.instance.defaultAddress;
      if (fallback == null) return;
      _address.text = fallback.text;
      _selectedAddressId = fallback.id;
      _lat = fallback.lat;
      _lng = fallback.lng;
    });
    await _refreshQuote();
  }

  @override
  void dispose() {
    _address.dispose();
    _phone.dispose();
    _coupon.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationNote = null;
    });
    final res = await locateDevice();
    if (!mounted) return;
    final pos = res.position;
    if (pos == null) {
      setState(() {
        _locating = false;
        _lat = null;
        _lng = null;
        _locationNote = _failText(res.fail);
      });
      return;
    }
    setState(() {
      _locating = false;
      _lat = pos.latitude;
      _lng = pos.longitude;
      // لو العميل كان مختار عنوان محفوظ، الموقع الجديد ممكن يكون مش مطابق
      // لنصه، فبنشيل الاختيار ونقول له يراجع العنوان.
      _locationNote = _selectedAddressId == null ? null : 'الموقع اتحدد من جهازك، وممكن يكون مختلف عن العنوان المحفوظ اللي اخترته. هنسألك تأكد أي واحد فيهم قبل ما الطلب يتم.';
      if (_selectedAddressId != null) {
        _pinTextMismatch = true;
        _mismatchAddressId = _selectedAddressId;
      }
      _selectedAddressId = null;
    });
    await _refreshQuote();
  }

  /// رسالة عربية واضحة: مين اللي منع الموقع، والعميل يعمل إيه،
  /// وإن التوصيل هيتحسب إزاي لحد ما الإذن يتفتح.
  String _failText(LocFail? fail) {
    final fee = Cart.instance.deliveryFee;
    final fallback = fee > 0
        ? 'الطلب هيكمل عادي برسوم توصيل المتجر الثابتة '
              '(${money(fee)} ج.م) بدل حساب المسافة.'
        : 'المتجر مش حاطط رسوم توصيل، فالطلب هيكمل من غير رسوم توصيل.';
    switch (fail) {
      case LocFail.serviceOff:
        return 'خدمة الموقع مقفولة على جهازك. افتحها من إعدادات الجهاز، '
            'وبعدها اضغط "استخدم موقعي الحالي". $fallback';
      case LocFail.denied:
        return kIsWeb
            ? 'المتصفح رفض إذن الموقع. من أيقونة القفل جنب عنوان الصفحة '
                  'اسمح بالموقع، وبعدها اضغط "استخدم موقعي الحالي". $fallback'
            : 'التطبيق مش مسموح له بالموقع. من إعدادات الموبايل > التطبيقات '
                  '> توصيله > الأذونات، اسمح بالموقع، وبعدها اضغط '
                  '"استخدم موقعي الحالي". $fallback';
      case LocFail.deniedForever:
        return kIsWeb
            ? 'إذن الموقع مرفوض نهائي في المتصفح. من إعدادات الموقع في '
                  'المتصفح اسمح بالموقع، وبعدها حدّث الصفحة. $fallback'
            : 'إذن الموقع مرفوض نهائي. من إعدادات الموبايل > التطبيقات > '
                  'توصيله > الأذونات، فعّل الموقع. $fallback';
      case LocFail.error:
      default:
        return 'مش قدرنا نحدد موقعك دلوقتي (يمكن الشبكة أو الـ GPS). '
            'جرّب "استخدم موقعي الحالي" تاني. $fallback';
    }
  }

  /// تسجيل الدخول من غير ما نضيع اللي كتبه العميل.
  Future<void> _signInFirst() async {
    final phone = normalizeEgyptPhone(_phone.text);
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AuthScreen(initialPhone: phone ?? '')),
    );
    if (!mounted) return;
    setState(() {
      if (ok == true) {
        _error = null;
        if (_phone.text.trim().isEmpty) {
          _phone.text = Api.instance.profile?.phone ?? '';
        }
      }
    });
  }

  /// النص والدبوس مش متطابقين: بنوقف الطلب ونسأل العميل يختار.
  /// إما نرجّع إحداثيات العنوان المحفوظ، أو يفضل على موقع الجهاز ويأكد
  /// إن النص المكتوب مطابق للمكان الجديد.
  Future<bool> _resolveAddressMismatch() async {
    final saved = _mismatchAddressId == null
        ? null
        : Addresses.instance.byId(_mismatchAddressId!);
    final canRestorePin = saved != null && saved.hasLocation;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('العنوان والدبوس مش متطابقين'),
        content: Text(
          canRestorePin
              ? 'النص المكتوب هو "${saved.label}"، والدبوس اتحط من موقع جهازك. '
                    'اختر واحد منهم عشان الطلب يتم بعنوان ودبوس من نفس المكان.'
              : 'العنوان المكتوب محفوظ من غير دبوس، والدبوس الحالي من موقع جهازك. '
                    'تأكد إن النص المكتوب هو نفس المكان اللي الدبوس عليه.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('رجوع'),
          ),
          if (canRestorePin)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'saved'),
              child: Text('استخدم دبوس "${saved.label}"'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'here'),
            child: const Text('الموقع الحالي صح والعنوان مطابق'),
          ),
        ],
      ),
    );
    if (!mounted) return false;
    if (choice == 'saved' && saved != null && saved.hasLocation) {
      setState(() {
        _selectedAddressId = saved.id;
        _address.text = saved.text;
        _lat = saved.lat;
        _lng = saved.lng;
        _pinTextMismatch = false;
        _mismatchAddressId = null;
        _locationNote = null;
      });
      await _refreshQuote();
      return mounted;
    }
    if (choice == 'here') {
      setState(() {
        _pinTextMismatch = false;
        _mismatchAddressId = null;
        _selectedAddressId = null;
        _locationNote = null;
      });
      return true;
    }
    return false;
  }

  /// بيتحقق من الكوبون على السيرفر ويعرض الخصم قبل التأكيد.
  /// السيرفر هو اللي بيحسب الخصم النهائي وقت place_order.
  Future<void> _applyCoupon() async {
    final cart = Cart.instance;
    final code = _coupon.text.trim();
    if (code.isEmpty) {
      setState(() {
        _couponError = 'اكتب كود الكوبون الأول.';
        _couponApplied = null;
        _discount = 0;
      });
      return;
    }
    setState(() {
      _couponBusy = true;
      _couponError = null;
    });
    try {
      final res = await Api.instance.couponPreview(
        storeId: cart.storeId!,
        code: code,
        subtotal: cart.subtotal,
      );
      if (!mounted) return;
      final ok = res['ok'] == true;
      setState(() {
        _couponBusy = false;
        if (ok) {
          _discount = (res['discount'] as num?)?.toDouble() ?? 0;
          _couponApplied = code.toUpperCase();
          _couponError = null;
        } else {
          _discount = 0;
          _couponApplied = null;
          _couponError = _couponReason(res);
        }
      });
      // الكوبون والعرض مبيتراكموش: بنعيد السؤال عشان عرض أول طلب يختفي
      // والإجمالي المقتبس يتشال.
      await _loadOffer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _couponBusy = false;
        _discount = 0;
        _couponApplied = null;
        _couponError = 'مش قدرنا نتأكد من الكوبون دلوقتي. جرب تاني.';
      });
    }
  }

  String _couponReason(Map<String, dynamic> res) {
    switch ('${res['reason'] ?? ''}') {
      case 'coupon_not_found':
        return 'الكود ده مش موجود. راجع الحروف وجرب تاني.';
      case 'coupon_inactive':
        return 'الكوبون ده متوقف.';
      case 'coupon_expired':
        return 'الكوبون ده انتهت صلاحيته.';
      case 'coupon_used_up':
        return 'الكوبون ده خلص عدد مرات استخدامه.';
      case 'coupon_min_order':
        final min = (res['min_order'] as num?)?.toDouble() ?? 0;
        return 'الكوبون ده للطلبات من ${money(min)} ج.م وطالع.';
      case 'coupon_already_used':
        return 'انت استعملت الكوبون ده قبل كده.';
      case 'coupon_first_order_only':
        return 'الكوبون ده لأول طلب بس، وانت عملت طلب قبل كده.';
      default:
        return 'الكوبون ده مش صالح للطلب.';
    }
  }

  Future<void> _submit() async {
    final cart = Cart.instance;
    final address = _address.text.trim();
    final phone = normalizeEgyptPhone(_phone.text);

    if (address.length < 6) {
      setState(() => _error = 'اكتب عنوان واضح: الشارع والمنطقة ورقم العمارة.');
      return;
    }
    if (phone == null) {
      setState(() => _error = 'اكتب رقم موبايل مصري صح، مثال 01012345678');
      return;
    }
    if (cart.isEmpty) {
      setState(() => _error = 'السلة فاضية.');
      return;
    }
    // الطلب مينفعش يخرج بنص عنوان ودبوس من مكانين مختلفين: لازم العميل
    // يختار واحد منهم الأول.
    if (_pinTextMismatch) {
      final resolved = await _resolveAddressMismatch();
      if (!resolved) {
        setState(() => _error = 'الطلب متوقف لحد ما تحدد العنوان والدبوس.');
        return;
      }
      if (!mounted) return;
    }

    // بوابة التأكيد: قبل أي كتابة. الحساب غير المؤكد بيتصفح عادي، لكن
    // الطلب نفسه ما بيتبعتش قبل تأكيد البريد.
    final verifyGate = await AuthVerify.gate();
    if (!mounted) return;
    if (verifyGate == VerifyGate.unknown) {
      setState(
        () => _error =
            'مش عارفين نتأكد إن بريدك اتأكد دلوقتي. اتأكد من النت وجرب تاني.',
      );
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
        // اتأكد: بنرجّعه لنفس الشاشة، والطلب ما اتبعتش لوحده.
        setState(
          () => _error = 'بريدك اتأكد. راجع الطلب واضغط تأكيد الطلب تاني.',
        );
      }
      return;
    }

    setState(() {
      _error = null;
      _busy = true;
    });

    try {
      if (!Api.instance.isLoggedIn) {
        setState(() {
          _error =
              'محتاج تسجل دخول الأول عشان نأكد الطلب. '
              'العنوان والرقم اللي كتبتهم محفوظين وهنرجعك لنفس الصفحة.';
        });
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(builder: (_) => AuthScreen(initialPhone: phone)),
        );
        if (ok != true) {
          if (mounted) {
            setState(() {
              _busy = false;
              _error = 'الطلب محتاج تسجيل دخول. اضغط "تسجيل الدخول" فوق.';
            });
          }
          return;
        }
        if (!mounted) return;
        setState(() => _error = null);
        // بنسيب الرقم اللي العميل كتبه زي ما هو، وبنستخدم رقم الحساب بس لو
        // الخانة فاضية. قبل كده كان رقم الحساب بيمسح الرقم اللي اتكتب،
        // وكان الزر بيوقف من غير أي رسالة.
        if (_phone.text.trim().isEmpty) {
          _phone.text = Api.instance.profile?.phone ?? '';
        }
        if (normalizeEgyptPhone(_phone.text) == null) {
          setState(() {
            _busy = false;
            _error = 'اكتب رقم موبايل مصري صح، مثال 01012345678';
          });
          return;
        }
      }

      final orderPhone = normalizeEgyptPhone(_phone.text) ?? phone;

      final row = await Api.instance.placeOrder(
        storeId: cart.storeId!,
        address: address,
        paymentMethod: 'cash',
        items: _itemsPayload,
        lat: _lat,
        lng: _lng,
        quotedFee: _quoteFee,
        quotedTotal: _quotedTotal,
        requestedFor: _requestedFor,
        coupon: _discount > 0 ? _couponApplied : null,
        requestId: _requestId,
        phone: orderPhone,
      );

      // الرقم بيتحفظ على الحساب بعد ما الطلب ينجح، مش قبله.
      if ((Api.instance.profile?.phone ?? '') != orderPhone) {
        try {
          await Api.instance.savePhone(orderPhone);
        } catch (_) {
          // الطلب نفسه نجح؛ حفظ الرقم يقدر يستنى.
        }
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_addressKey, address);

      if (!mounted) return;
      final placed = PlacedOrder(
        orderId: '${row['id'] ?? ''}',
        storeName: '${row['store_name'] ?? cart.storeName}',
        orderNumber: '${row['order_number'] ?? ''}',
        address: '${row['address'] ?? address}',
        payment: 'كاش عند الاستلام',
        total: (row['total'] as num?)?.toDouble() ?? cart.total,
        itemCount: cart.count,
        distanceKm: (row['distance_km'] as num?)?.toDouble(),
        feeFromDistance: '${row['fee_source'] ?? ''}' == 'distance',
      );
      cart.clear();
      // الطلب ممكن يكون خلّص آخر كمية من صنف، فالكاش بتاع المنيو بقى قديم.
      Api.clearMenuCache(cart.storeId);
      // بنقفل صفحات السلة والطلب، فالرجوع من شاشة التأكيد بيرجع للرئيسية
      // مش لسلة فاضية.
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => ConfirmScreen(order: placed)),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!mounted) return;
      // السيرفر بيرفض لو سعر التوصيل اللي العميل شافه اتغير. مش بنخصم
      // ولا بنزود من غير ما العميل يشوف الرقم الجديد ويوافق عليه.
      final msg = e.toString();
      // السيرفر قال إن صنف بقى غير متاح: الكاش بقى قديم، بنخرجه عشان
      // المحاولة الجاية تجيب المنيو الحقيقي.
      if (msg.contains('item_not_available')) {
        Api.clearMenuCache(cart.storeId);
      }
      final minIdx = msg.indexOf('min_order:');
      if (minIdx >= 0) {
        final raw = msg.substring(minIdx + 'min_order:'.length);
        final numText = RegExp(r'[0-9.]+').firstMatch(raw)?.group(0) ?? '';
        final minAmount = double.tryParse(numText);
        setState(() {
          _busy = false;
          _error = minAmount == null
              ? 'المتجر ده ليه حد أدنى للطلب. زوّد شوية في السلة وجرب تاني.'
              : 'أقل مبلغ للطلب من المتجر ده ${money(minAmount)} ج.م. '
                    'زوّد ${money(minAmount - cart.subtotal)} ج.م في السلة وجرب تاني.';
        });
        return;
      }
      final i = msg.indexOf('fee_changed:');
      if (i >= 0) {
        final raw = msg.substring(i + 'fee_changed:'.length);
        final numText = RegExp(r'[0-9.]+').firstMatch(raw)?.group(0) ?? '';
        final newFee = double.tryParse(numText);
        setState(() {
          _busy = false;
          if (newFee != null) _quoteFee = newFee;
          _error = newFee == null
              ? 'سعر التوصيل اتغير. راجع الإجمالي وجرب تاني.'
              : 'سعر التوصيل بقى ${money(newFee)} ج.م. '
                    'راجع الإجمالي، ولو موافق اضغط تأكيد الطلب تاني.';
        });
        return;
      }
      final ti = msg.indexOf('total_changed:');
      if (ti >= 0) {
        final raw = msg.substring(ti + 'total_changed:'.length);
        final numText = RegExp(r'[0-9.]+').firstMatch(raw)?.group(0) ?? '';
        final newTotal = double.tryParse(numText);
        setState(() {
          _busy = false;
          _error = newTotal == null
              ? 'الإجمالي اتغير. راجع الطلب وجرب تاني.'
              : 'الإجمالي بقى ${money(newTotal)} ج.م. راجع الرقم، ولو موافق '
                  'اضغط تأكيد الطلب تاني.';
        });
        // بنعيد تسعير السلة من السيرفر عشان اللي يظهر تاني هو الصح.
        await _loadOffer();
        return;
      }
      setState(() {
        _busy = false;
        _error = arabicError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = Cart.instance;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Theme(
        data: buildAppTheme(),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('إتمام الطلب'),
            backgroundColor: _orange,
            foregroundColor: AppColors.text,
          ),
          body: ListenableBuilder(
            listenable: cart,
            builder: (context, _) {
              if (cart.isEmpty) {
                return const Center(child: Text('السلة فاضية.'));
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!Api.instance.isLoggedIn) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1E6),
                        borderRadius: BorderRadius.circular(AppRadius.inner),
                        border: Border.all(color: const Color(0xFFFFD3B0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.lock_outline,
                                size: 18,
                                color: AppColors.primaryInk,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'محتاج تسجل دخول الأول',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'عشان نأكد الطلب لازم يكون عندك حساب. العنوان والرقم اللي كتبتهم محفوظين وهيفضلوا زي ما هما.',
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: OutlinedButton(
                              onPressed: _busy ? null : _signInFirst,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primaryInk,
                                side: const BorderSide(color: _orange),
                              ),
                              child: const Text('تسجيل الدخول'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    'الطلب من ${cart.storeName}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (_offerCard(cart) != null) ...[
                    const SizedBox(height: 12),
                    _offerCard(cart)!,
                  ],
                  const SizedBox(height: 14),
                  if (Addresses.instance.count > 0) _savedAddressPicker(),
                  _label('عنوان التوصيل'),
                  TextField(
                    controller: _address,
                    minLines: 2,
                    maxLines: 3,
                    decoration: _decoration(
                      'الشقة، الشارع، المنطقة، وأقرب علامة مميزة',
                    ),
                  ),
                  const SizedBox(height: 14),
                  _label('رقم الموبايل'),
                  KeyboardActions.done(
                    enabled: defaultTargetPlatform == TargetPlatform.iOS,
                    child: TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: _decoration('01xxxxxxxxx'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _label('موقع التوصيل'),
                  _locationCard(),
                  _label('طريقة الدفع'),
                  _paymentOption(),
                  const SizedBox(height: 18),
                  _label('وقت التوصيل'),
                  _deliveryTimeCard(),
                  const SizedBox(height: 18),
                  _label('كود الخصم'),
                  _couponCard(),
                  const SizedBox(height: 12),
                  _summary(cart),
                  if (_feeLine.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _feeLine,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFF6B00),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (cart.deliveryFee <= 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'المتجر مش حاطط رسوم توصيل، فالتوصيل في الطلب ده مجاني.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.orange),
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Text(
                    'السعر النهائي بيتحسب في السيرفر من أسعار المنيو الحقيقية وقت تأكيد الطلب.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              );
            },
          ),
          bottomNavigationBar: ListenableBuilder(
            listenable: cart,
            builder: (context, _) {
              if (cart.isEmpty) return const SizedBox.shrink();
              return SafeArea(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_error != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.text,
                                ),
                              )
                            : const Text('تأكيد الطلب'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// بطاقة الموقع: بتوضح المسافة والرسوم قبل التأكيد.
  Widget _locationCard() {
    final cart = Cart.instance;
    final km = _distance;
    final storeHasLocation = cart.storeLat != null && cart.storeLng != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: AppElevation.cardBorder,
        boxShadow: AppElevation.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.location_on,
                size: 20,
                color: km == null ? Colors.grey : _orange,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  km == null
                      ? 'عشان نحسب التوصيل من مكانك الحقيقي، محتاجين إذن الموقع'
                      : 'المسافة للمتجر: ${distanceLabel(km)}',
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
          if (km != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.delivery_dining, size: 20, color: AppColors.primaryInk),
                const SizedBox(width: 8),
                Text(
                  'رسوم التوصيل: ${money(_deliveryFee)} ج.م',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryInk,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (_locationNote != null) ...[
            Text(
              _locationNote!,
              style: const TextStyle(fontSize: 12, color: Colors.redAccent),
            ),
            const SizedBox(height: 6),
          ],
          if (!storeHasLocation && _locationNote == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'المتجر لسه محدش حدد مكانه، فالتوصيل برسوم المتجر الثابتة.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _locating ? null : _locate,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryInk,
                side: const BorderSide(color: _orange),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.inner),
                ),
              ),
              icon: _locating
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location, size: 18),
              label: Text(
                _locating
                    ? 'بنجيب موقعك...'
                    : (km == null ? 'استخدم موقعي الحالي' : 'تحديث موقعي'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// اختيار عنوان محفوظ بيحدّث نص العنوان ومكان الدبوس مع بعض.
  Future<void> _selectSavedAddress(SavedAddress address) async {
    setState(() {
      _address.text = address.text;
      _selectedAddressId = address.id;
      _lat = address.lat;
      _lng = address.lng;
      _pinTextMismatch = !address.hasLocation;
      _mismatchAddressId = address.hasLocation ? null : address.id;
      _locationNote = address.hasLocation ? null : 'العنوان ده محفوظ من غير مكان دبوس. اضغط "استخدم موقعي الحالي" عشان رسوم التوصيل تتحسب من مكانك، وبعدها أكد العنوان قبل الطلب.';
    });
    await _refreshQuote();
  }

  /// العناوين المحفوظة: الضغط على عنوان بيملا خانة العنوان ومكان الدبوس.
  /// مسار الطلب نفسه (place_order والتأكيد) مش بيتغير.
  Widget _savedAddressPicker() {
    return ListenableBuilder(
      listenable: Addresses.instance,
      builder: (context, _) {
        final items = Addresses.instance.all;
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('عناوينك المحفوظة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final address in items)
                  ChoiceChip(
                    selected: address.id == _selectedAddressId,
                    avatar: Icon(
                      address.isDefault
                          ? Icons.star
                          : Icons.location_on_outlined,
                      size: 18,
                      color: AppColors.primaryInk,
                    ),
                    label: Text(address.label),
                    backgroundColor: Colors.white,
                    selectedColor: const Color(0xFFFFF1E5),
                    labelStyle: TextStyle(
                      color: address.id == _selectedAddressId
                          ? _orange
                          : Colors.black87,
                      fontWeight: address.id == _selectedAddressId
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.inner),
                      side: BorderSide(
                        color: address.id == _selectedAddressId
                            ? _orange
                            : Colors.grey.shade300,
                      ),
                    ),
                    onSelected: (_) => _selectSavedAddress(address),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        );
      },
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: AppText.caption),
  );

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.inner),
      borderSide: const BorderSide(color: AppColors.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.inner),
      borderSide: const BorderSide(color: AppColors.line),
    ),
  );

  Widget _paymentOption() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: _orange, width: 1.2),
      ),
      child: Row(
        children: [
          const Text('💵', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'كاش عند الاستلام',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 2),
                Text(
                  'تدفع للمندوب لما الطلب يوصلك',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              color: _orange,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check, size: 13, color: AppColors.text),
          ),
        ],
      ),
    );
  }

  Widget _summary(Cart cart) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: [
          BoxShadow(
            color: Color(0x14101828),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          for (final line in cart.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${line.name} ×${line.qty}',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                  Text(
                    '${money(line.total)} ج.م',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ],
              ),
            ),
          const Divider(height: 18),
          _sumRow('التوصيل', '${money(_deliveryFee)} ج.م'),
          if (_discount > 0)
            _sumRow(
              'خصم الكوبون ($_couponApplied)',
              '-${money(_discount)} ج.م',
            ),
          if (_offerDiscount > 0)
            _sumRow('خصم أول طلب', '-${money(_offerDiscount)} ج.م'),
          if (_serviceFee > 0)
            _sumRow('رسوم الخدمة', '${money(_serviceFee)} ج.م'),
          _sumRow(
            'الإجمالي',
            '${money(_quotedTotal ?? (cart.subtotal + _deliveryFee - _discount))} ج.م',
            bold: true,
          ),
        ],
      ),
    );
  }

  /// كارت عرض أول طلب: النص من السيرفر زي ما هو. لو العميل مش مستحق،
  /// أو فيه كوبون متطبق، بيرجع null فمفيش أي حاجة بتتعرض.
  Widget? _offerCard(Cart cart) {
    if (!_offer.showsFor(
        subtotal: cart.subtotal, couponApplied: _discount > 0)) {
      return null;
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.inner),
        border: Border.all(color: const Color(0xFFFFD3B0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.local_offer_outlined,
              size: 18, color: AppColors.primaryInk),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _offer.label,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                if (_offerDiscount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'هيتخصم ${money(_offerDiscount)} ج.م من الطلب ده.',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.primaryInk),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// اختيار وقت التوصيل: «دلوقتي» (الافتراضي) أو وقت لاحق من شرائح
  /// المتجر. لو مفيش شرائح، بيظهر «دلوقتي» بس ومفيش اختيار تاني.
  Widget _deliveryTimeCard() {
    final now = DateTime.now();
    final hasSlots = _slots.isNotEmpty;
    final chosen = _requestedFor;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: const Color(0xFFE6E6E6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, size: 18, color: AppColors.primaryInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  chosen == null
                      ? 'التوصيل في أقرب وقت ممكن'
                      : 'التوصيل ${requestedForLabel(chosen, now: now)}',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (hasSlots) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _timeChip(
                  label: 'دلوقتي',
                  selected: chosen == null,
                  onTap: () => setState(() => _requestedFor = null),
                ),
                const SizedBox(width: 8),
                _timeChip(
                  label: chosen == null ? 'اختار وقت' : 'تغيير الوقت',
                  selected: chosen != null,
                  onTap: _pickDeliveryTime,
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 4),
            const Text(
              'المتجر لسه محددش مواعيده، فبنسلّم في أقرب وقت ممكن.',
              style: TextStyle(fontSize: 11.5, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  Widget _timeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primarySoft : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? AppColors.primaryInk : const Color(0xFFE6E6E6),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.primaryInk : Colors.black54,
            ),
          ),
        ),
      ),
    );
  }

  /// نافذة اختيار الوقت: يوم بيوم، وكل يوم شرائحه.
  Future<void> _pickDeliveryTime() async {
    if (_slots.isEmpty) return;
    final now = DateTime.now();
    final days = groupSlotsByDay(_slots);
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Theme(
        data: buildAppTheme(),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('اختار وقت التوصيل', style: AppText.sectionTitle),
                const SizedBox(height: 4),
                const Text(
                  'المواعيد المتاحة حسب مواعيد المتجر ووقت التحضير.',
                  style: AppText.caption,
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final day in days) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 8),
                          child: Text(
                            slotDayLabel(day.day, now),
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final slot in day.slots)
                              OutlinedButton(
                                onPressed: () => Navigator.pop(ctx, slot),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.primaryInk,
                                  side: const BorderSide(
                                      color: Color(0xFFE6E6E6)),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                ),
                                child: Text(slotTimeLabel(slot),
                                    style: const TextStyle(fontSize: 13)),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _requestedFor = picked);
  }

  Widget _couponCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: const Color(0xFFE6E6E6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyboardActions(
            enabled: defaultTargetPlatform == TargetPlatform.iOS,
            navigation: KeyboardNavigation.none,
            submitText: 'Done',
            onSubmit: () => _applyCoupon(),
            child: TextField(
              controller: _coupon,
              textCapitalization: TextCapitalization.characters,
              decoration: _decoration('اكتب الكود لو معاك'),
              onSubmitted: (_) => _applyCoupon(),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: _couponBusy ? null : _applyCoupon,
              style: FilledButton.styleFrom(backgroundColor: _orange),
              child: _couponBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.text,
                      ),
                    )
                  : const Text('تطبيق الكود'),
            ),
          ),
          if (_couponError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _couponError!,
                style: const TextStyle(fontSize: 12.5, color: Colors.red),
              ),
            ),
          if (_discount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'الكوبون $_couponApplied اتطبق: خصم ${money(_discount)} ج.م',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF1B8A3A),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sumRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 15 : 13.5,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: bold ? AppColors.text : AppColors.textMuted,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 15 : 13.5,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: bold ? _orange : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
