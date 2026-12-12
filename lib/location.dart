import 'package:geolocator/geolocator.dart';

/// موقع الجهاز الحالي، أو null لو المستخدم رفض الإذن أو الجهاز مش قادر يحدده.
/// السلة والطلب بيكملوا عادي في الحالة دي، ورسوم التوصيل بتبقى رسوم المتجر.
Future<Position?> currentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  } catch (_) {
    return null;
  }
}
