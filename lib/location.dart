import 'package:geolocator/geolocator.dart';

/// سبب فشل قراءة الموقع، عشان نقدر نقول للعميل يعمل إيه بالظبط.
enum LocFail { serviceOff, denied, deniedForever, error }

class LocResult {
  final Position? position;
  final LocFail? fail;
  const LocResult.ok(this.position) : fail = null;
  const LocResult.fail(this.fail) : position = null;
  bool get ok => position != null;
}

/// موقع الجهاز الحالي مع سبب واضح لو فشل.
Future<LocResult> locateDevice() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocResult.fail(LocFail.serviceOff);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      return const LocResult.fail(LocFail.denied);
    }
    if (permission == LocationPermission.deniedForever) {
      return const LocResult.fail(LocFail.deniedForever);
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return LocResult.ok(pos);
  } catch (_) {
    return const LocResult.fail(LocFail.error);
  }
}

/// موقع الجهاز الحالي، أو null لو المستخدم رفض الإذن أو الجهاز مش قادر يحدده.
/// السلة والطلب بيكملوا عادي في الحالة دي، ورسوم التوصيل بتبقى رسوم المتجر.
Future<Position?> currentPosition() async => (await locateDevice()).position;
