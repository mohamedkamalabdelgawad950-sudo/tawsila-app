import 'package:url_launcher/url_launcher.dart';

/// لينك خرائط جوجل: بالإحداثيات لو معانا، وإلا بالعنوان المكتوب.
Uri mapsUri({double? lat, double? lng, String? query}) {
  if (lat != null && lng != null) {
    final coords = '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
    return Uri.parse('https://www.google.com/maps/search/?api=1&query=$coords');
  }
  final text = Uri.encodeComponent((query ?? '').trim());
  return Uri.parse('https://www.google.com/maps/search/?api=1&query=$text');
}

/// بيفتح تطبيق الخرائط على الموبايل (أو تاب جديد على الويب).
Future<bool> openInMaps({double? lat, double? lng, String? query}) async {
  if (lat == null && lng == null && (query ?? '').trim().isEmpty) return false;
  final uri = mapsUri(lat: lat, lng: lng, query: query);
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

double? asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
