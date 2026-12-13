import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawsila/models/addresses.dart';

/// سيرفر وهمي في الذاكرة بيحاكي جدول `addresses`: نفس شكل الصفوف، و
/// `updated_at` بيتحدث مع أي كتابة زي الـtrigger في الداتابيز.
class FakeAddressServer implements AddressesRemote {
  final Map<String, Map<String, dynamic>> rows = {};
  final List<String> deletedIds = [];
  int _seq = 0;
  DateTime clock = DateTime.now();

  void _tick() => clock = clock.add(const Duration(seconds: 1));

  /// بنقدّم ساعة السيرفر، عشان نحاكي كتابة من جهاز تاني بعد تغيير محلي.
  void advance([Duration by = const Duration(minutes: 1)]) {
    clock = clock.add(by);
  }

  /// تعديل مباشر على السيرفر كأنه جاي من جهاز تاني.
  void serverTouch(String id, {String? address, String? label}) {
    final row = rows[id];
    if (row == null) return;
    _tick();
    if (address != null) row['address'] = address;
    if (label != null) row['label'] = label;
    row['updated_at'] = clock.toIso8601String();
  }

  @override
  Future<List<Map<String, dynamic>>> fetch() async => [
        for (final row in rows.values) Map<String, dynamic>.from(row),
      ];

  @override
  Future<Map<String, dynamic>?> add({
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) async {
    _seq++;
    _tick();
    final id = 'srv-$_seq';
    rows[id] = {
      'id': id,
      'label': label,
      'address': address,
      'lat': lat,
      'lng': lng,
      'is_default': false,
      'created_at': clock.toIso8601String(),
      'updated_at': clock.toIso8601String(),
    };
    return Map<String, dynamic>.from(rows[id]!);
  }

  @override
  Future<Map<String, dynamic>?> update(
    String id, {
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) async {
    final row = rows[id];
    if (row == null) return null;
    _tick();
    row['label'] = label;
    row['address'] = address;
    row['lat'] = lat;
    row['lng'] = lng;
    row['updated_at'] = clock.toIso8601String();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<void> setDefault(String id, bool isDefault) async {
    final row = rows[id];
    if (row == null) return;
    _tick();
    row['is_default'] = isDefault;
    row['updated_at'] = clock.toIso8601String();
  }

  @override
  Future<void> delete(String id) async {
    rows.remove(id);
    deletedIds.add(id);
  }

  Map<String, dynamic>? rowFor(String label) {
    for (final row in rows.values) {
      if (row['label'] == label) return row;
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAddressServer server;
  late Addresses deviceA;
  late Addresses deviceB;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeAddressServer();
    deviceA = Addresses.test(remote: server, prefsKey: 'td_addresses_device_a');
    deviceB = Addresses.test(remote: server, prefsKey: 'td_addresses_device_b');
    await deviceA.restore();
    await deviceB.restore();
  });

  group('جهازين على نفس الحساب', () {
    test('عنوان ضافه جهاز أ بيفضل موجود لما جهاز ب يعمل مزامنة', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      expect(server.rows, hasLength(1));

      // جهاز ب فاضي تمامًا (تثبيت جديد) — زمان كان بيمسح العنوان هنا.
      await deviceB.syncWithAccount();

      expect(deviceB.count, 1);
      expect(deviceB.all.single.label, 'البيت');
      expect(server.rows, hasLength(1));
      expect(server.deletedIds, isEmpty);
    });

    test('مزامنة جهاز ب مرتين متتاليتين مبتمسحش عنوان جهاز أ', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();

      await deviceB.syncWithAccount();
      await deviceB.syncWithAccount();

      expect(server.rows, hasLength(1));
      expect(deviceB.count, 1);
    });

    test('حذف من جهاز ب بيتنشر لجهاز أ ومبيمسحش عنوان تاني', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceA.add(label: 'الشغل', text: 'شارع الجيش، شبين الكوم');
      await deviceA.syncWithAccount();
      expect(server.rows, hasLength(2));

      await deviceB.syncWithAccount();
      expect(deviceB.count, 2);

      final work = deviceB.all.firstWhere((a) => a.label == 'الشغل');
      await deviceB.remove(work.id);
      await deviceB.syncWithAccount();

      expect(server.rows, hasLength(1));
      expect(server.rowFor('البيت'), isNotNull);

      await deviceA.syncWithAccount();
      expect(deviceA.count, 1);
      expect(deviceA.all.single.label, 'البيت');
    });

    test('الحذف بيتبعت للسيرفر مرة واحدة بس', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();

      await deviceB.remove(deviceB.all.single.id);
      await deviceB.syncWithAccount();
      await deviceB.syncWithAccount();

      expect(server.deletedIds, hasLength(1));
    });

    test('عنوان ضافه جهاز تاني بينزل عند الجهاز اللي عمل مزامنة', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();

      await deviceA.add(label: 'الشغل', text: 'شارع الجيش، شبين الكوم');
      await deviceA.syncWithAccount();

      await deviceB.syncWithAccount();
      expect(deviceB.count, 2);
      expect(deviceB.all.map((a) => a.label), containsAll(['البيت', 'الشغل']));
    });

    test('تعديل عنوان من جهاز بيتنشر للجهاز التاني', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();

      final id = deviceB.all.single.id;
      await deviceB.update(id, label: 'بيت العيلة', text: 'شارع الجمهورية، أشمون');
      await deviceB.syncWithAccount();

      await deviceA.syncWithAccount();
      expect(deviceA.all.single.label, 'بيت العيلة');
    });

    test('الافتراضي بيتنشر بين الأجهزة', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceA.add(label: 'الشغل', text: 'شارع الجيش، شبين الكوم');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();

      final work = deviceB.all.firstWhere((a) => a.label == 'الشغل');
      await deviceB.setDefault(work.id);
      await deviceB.syncWithAccount();

      await deviceA.syncWithAccount();
      expect(deviceA.defaultAddress?.label, 'الشغل');
      expect(
        server.rows.values.where((row) => row['is_default'] == true),
        hasLength(1),
      );
    });

    test('مكان الدبوس بيتزامن مع العنوان', () async {
      await deviceA.add(
        label: 'البيت',
        text: 'شارع الجمهورية، أشمون',
        lat: 30.5342,
        lng: 31.0047,
      );
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();

      expect(deviceB.all.single.hasLocation, isTrue);
      expect(deviceB.all.single.lat, 30.5342);
      expect(deviceB.all.single.lng, 31.0047);
    });
  });

  group('حل التعارض بالأحدث', () {
    test('لو السيرفر أحدث من تعديلنا، بناخد نسخة السيرفر', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();
      final id = deviceB.all.single.id;

      // تعديل محلي على ب لسه ما اترفعش.
      await deviceB.update(id, text: 'عنوان من جهاز ب');
      // وفي نفس الوقت جهاز تاني عدّل نفس الصف بعد كده.
      server.advance();
      server.serverTouch(id, address: 'عنوان أحدث من جهاز تاني');

      await deviceB.syncWithAccount();

      expect(deviceB.all.single.text, 'عنوان أحدث من جهاز تاني');
      expect(server.rows[id]!['address'], 'عنوان أحدث من جهاز تاني');
    });

    test('لو تعديلنا أحدث، بيترفع ومبيكتبش عليه السيرفر', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();
      final id = deviceB.all.single.id;

      await deviceB.update(id, text: 'عنوان أحدث من جهاز ب');
      await deviceB.syncWithAccount();

      expect(server.rows[id]!['address'], 'عنوان أحدث من جهاز ب');
      await deviceA.syncWithAccount();
      expect(deviceA.all.single.text, 'عنوان أحدث من جهاز ب');
    });

    test('حذف قديم مبيمسحش صف اتعدل بعده على السيرفر', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.syncWithAccount();
      await deviceB.syncWithAccount();
      final id = deviceB.all.single.id;

      await deviceB.remove(id);
      server.advance();
      server.serverTouch(id, address: 'عنوان اتعدل بعد الحذف');

      await deviceB.syncWithAccount();

      // الصف اتعدل بعد الحذف، فبيرجع عندنا بدل ما يتمسح.
      expect(deviceB.count, 1);
      expect(server.rows, hasLength(1));
      expect(deviceB.all.single.text, 'عنوان اتعدل بعد الحذف');
    });
  });

  group('المزامنة لوحدها', () {
    test('لو السيرفر وقع، العناوين بتفضل على الجهاز والتغييرات مستنية', () async {
      final broken = _BrokenServer();
      final device = Addresses.test(remote: broken, prefsKey: 'td_addresses_broken');
      await device.restore();

      final added = await device.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      expect(added, isNotNull);
      await device.syncWithAccount();

      expect(device.count, 1);
      expect(device.hasPendingChanges, isTrue);
      expect(device.syncedWithAccount, isFalse);
    });
  });

  group('العناوين المحفوظة على الجهاز', () {
    test('أول عنوان بيبقى افتراضي لوحده', () async {
      final address = await deviceA.add(
        label: 'البيت',
        text: 'شارع الجمهورية، أشمون، المنوفية',
      );
      expect(address!.isDefault, isTrue);
      expect(deviceA.defaultAddress?.label, 'البيت');
    });

    test('عنوان جديد افتراضي بيشيل الافتراضي عن القديم', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.add(
        label: 'الشغل',
        text: 'شارع الجيش، شبين الكوم',
        makeDefault: true,
      );
      expect(deviceA.defaultAddress?.label, 'الشغل');
      expect(deviceA.all.where((a) => a.isDefault), hasLength(1));
    });

    test('حذف الافتراضي بينقل الافتراضي لعنوان تاني', () async {
      final home =
          await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.add(label: 'الشغل', text: 'شارع الجيش، شبين الكوم');
      await deviceA.remove(home!.id);
      expect(deviceA.count, 1);
      expect(deviceA.defaultAddress?.label, 'الشغل');
      expect(deviceA.all.single.isDefault, isTrue);
    });

    test('العنوان القصير مش بيتحفظ', () async {
      expect(await deviceA.add(label: 'البيت', text: 'شبرا'), isNull);
      expect(deviceA.isEmpty, isTrue);
    });

    test('اسم العنوان الفاضي بيبقى "عنوان"', () async {
      final address =
          await deviceA.add(label: '  ', text: 'شارع الجمهورية، أشمون');
      expect(address!.label, 'عنوان');
    });

    test('العناوين بتفضل بعد ما التطبيق يقفل ويفتح', () async {
      await deviceA.add(label: 'البيت', text: 'شارع الجمهورية، أشمون');
      await deviceA.add(
        label: 'الشغل',
        text: 'شارع الجيش، شبين الكوم',
        makeDefault: true,
      );
      await deviceA.restore();
      expect(deviceA.count, 2);
      expect(deviceA.defaultAddress?.label, 'الشغل');
    });

    test('النسخة القديمة من الملف المحفوظ (ليستة) بتتقري عادي', () async {
      SharedPreferences.setMockInitialValues({
        'td_addresses_guest': jsonEncode([
          {
            'id': 'addr-1',
            'label': 'البيت',
            'text': 'شارع الجمهورية، أشمون',
            'is_default': true,
            'created_at': '2026-12-13T18:00:00.000',
          }
        ]),
      });
      final device = Addresses.test(remote: FakeAddressServer(), prefsKey: 'td_addresses_guest');
      await device.restore();
      expect(device.count, 1);
      expect(device.defaultAddress?.label, 'البيت');
    });
  });
}

/// سيرفر بيرمي استثناء، لمحاكاة الجدول اللي لسه مش متفعّل.
class _BrokenServer implements AddressesRemote {
  @override
  Future<List<Map<String, dynamic>>> fetch() async => throw Exception('offline');

  @override
  Future<Map<String, dynamic>?> add({
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) async =>
      throw Exception('offline');

  @override
  Future<Map<String, dynamic>?> update(
    String id, {
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) async =>
      throw Exception('offline');

  @override
  Future<void> setDefault(String id, bool isDefault) async =>
      throw Exception('offline');

  @override
  Future<void> delete(String id) async => throw Exception('offline');
}
