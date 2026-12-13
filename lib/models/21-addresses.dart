import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';

/// عنوان محفوظ للعميل، ومعاه مكان الدبوس لو اتحدد.
class SavedAddress {
  final String id;
  final String label;
  final String text;
  final double? lat;
  final double? lng;
  final bool isDefault;
  final DateTime createdAt;

  /// آخر وقت اتغير فيه العنوان على الجهاز (أو وقت السيرفر لما بنستقبل صف).
  final DateTime updatedAt;

  /// آخر `updated_at` شفناه من السيرفر للصف ده. بيستخدم عشان نعرف إذا حد
  /// تاني عدّل الصف بعد آخر مزامنة، من غير ما نعتمد على ساعة الجهاز.
  final DateTime? serverUpdatedAt;

  const SavedAddress({
    required this.id,
    required this.label,
    required this.text,
    this.lat,
    this.lng,
    required this.isDefault,
    required this.createdAt,
    DateTime? updatedAt,
    this.serverUpdatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  /// العنوان متحفظ معاه مكان الدبوس؟
  bool get hasLocation => lat != null && lng != null;

  SavedAddress copyWith({
    String? id,
    String? label,
    String? text,
    double? lat,
    double? lng,
    bool? isDefault,
    DateTime? updatedAt,
    DateTime? serverUpdatedAt,
  }) =>
      SavedAddress(
        id: id ?? this.id,
        label: label ?? this.label,
        text: text ?? this.text,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        isDefault: isDefault ?? this.isDefault,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        serverUpdatedAt: serverUpdatedAt ?? this.serverUpdatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'text': text,
        'lat': lat,
        'lng': lng,
        'is_default': isDefault,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'server_updated_at': serverUpdatedAt?.toIso8601String(),
      };

  factory SavedAddress.fromJson(Map<String, dynamic> json) => SavedAddress(
        id: '${json['id'] ?? ''}',
        label: '${json['label'] ?? ''}',
        text: '${json['text'] ?? ''}',
        lat: (json['lat'] as num?)?.toDouble(),
        lng: (json['lng'] as num?)?.toDouble(),
        isDefault: json['is_default'] == true,
        createdAt:
            DateTime.tryParse('${json['created_at'] ?? ''}') ?? DateTime.now(),
        updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}'),
        serverUpdatedAt:
            DateTime.tryParse('${json['server_updated_at'] ?? ''}'),
      );

  /// بيحوّل صف جدول `addresses` لعنوان.
  factory SavedAddress.fromRow(Map<String, dynamic> row) => SavedAddress(
        id: '${row['id'] ?? ''}',
        label: '${row['label'] ?? ''}',
        text: '${row['address'] ?? ''}',
        lat: (row['lat'] as num?)?.toDouble(),
        lng: (row['lng'] as num?)?.toDouble(),
        isDefault: row['is_default'] == true,
        createdAt:
            DateTime.tryParse('${row['created_at'] ?? ''}') ?? DateTime.now(),
        updatedAt: DateTime.tryParse('${row['updated_at'] ?? ''}'),
        serverUpdatedAt: DateTime.tryParse('${row['updated_at'] ?? ''}'),
      );
}

/// تغيير محلي لسه ما وصلش للسيرفر. بنتبعه صريح عشان الحذف ما يتخمنش أبدًا
/// من الفرق بين القائمة المحلية وصفوف السيرفر.
class PendingAddressChange {
  /// add / update / delete
  final String op;

  /// معرّف محلي (add لسه ما اترفعش) أو معرّف سيرفر.
  final String id;

  /// وقت التغيير المحلي.
  final DateTime at;

  /// آخر `updated_at` كنا عارفينه للصف وقت التغيير. لو السيرفر بقى مختلف
  /// عنه يبقى حد تاني عدّل الصف، والتعارض بيتحل بالأحدث.
  final DateTime? serverUpdatedAt;

  const PendingAddressChange({
    required this.op,
    required this.id,
    required this.at,
    this.serverUpdatedAt,
  });

  Map<String, dynamic> toJson() => {
        'op': op,
        'id': id,
        'at': at.toIso8601String(),
        'server_updated_at': serverUpdatedAt?.toIso8601String(),
      };

  factory PendingAddressChange.fromJson(Map<String, dynamic> json) =>
      PendingAddressChange(
        op: '${json['op'] ?? ''}',
        id: '${json['id'] ?? ''}',
        at: DateTime.tryParse('${json['at'] ?? ''}') ?? DateTime.now(),
        serverUpdatedAt:
            DateTime.tryParse('${json['server_updated_at'] ?? ''}'),
      );
}

/// عنوان على السيرفر اتغير عن اللي عندنا؟
bool addressDiffers(SavedAddress local, Map<String, dynamic> row) {
  if ('${row['label'] ?? ''}' != local.label) return true;
  if ('${row['address'] ?? ''}' != local.text) return true;
  final lat = (row['lat'] as num?)?.toDouble();
  final lng = (row['lng'] as num?)?.toDouble();
  return lat != local.lat || lng != local.lng;
}

/// الواجهة اللي المزامنة بتكلم بيها السيرفر. في التطبيق بتروح لـApi، وفي
/// الاختبارات بتروح لسيرفر وهمي.
abstract class AddressesRemote {
  Future<List<Map<String, dynamic>>> fetch();

  Future<Map<String, dynamic>?> add({
    required String label,
    required String address,
    double? lat,
    double? lng,
  });

  Future<Map<String, dynamic>?> update(
    String id, {
    required String label,
    required String address,
    double? lat,
    double? lng,
  });

  Future<void> setDefault(String id, bool isDefault);

  Future<void> delete(String id);
}

class _ApiAddressesRemote implements AddressesRemote {
  const _ApiAddressesRemote();

  @override
  Future<List<Map<String, dynamic>>> fetch() => Api.instance.fetchAddresses();

  @override
  Future<Map<String, dynamic>?> add({
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) =>
      Api.instance.addAddress(
          label: label, address: address, lat: lat, lng: lng);

  @override
  Future<Map<String, dynamic>?> update(
    String id, {
    required String label,
    required String address,
    double? lat,
    double? lng,
  }) =>
      Api.instance.updateAddress(id,
          label: label, address: address, lat: lat, lng: lng);

  @override
  Future<void> setDefault(String id, bool isDefault) =>
      Api.instance.setAddressDefault(id, isDefault);

  @override
  Future<void> delete(String id) => Api.instance.deleteAddress(id);
}

/// العناوين المحفوظة: العميل بيحفظ أكتر من عنوان، وواحد منهم افتراضي.
///
/// بتتحفظ على الجهاز على طول (فبتشتغل من غير نت)، وبتتزامن مع جدول
/// `addresses` على السيرفر للحساب المسجل دخول، عشان تفضل معاه لو غيّر
/// الموبايل أو مسح بيانات التطبيق.
///
/// المزامنة:
///  * التغييرات المحلية (إضافة/تعديل/حذف) بتتسجل صريح في قائمة معلّقة،
///    والحذف بيتبعت للسيرفر بس لما العميل يحذف بنفسه.
///  * كل مزامنة بتسحب صفوف السيرفر وبتطابقها باللي عندنا، والتعارض بيتحل
///    لصالح الأحدث (`updated_at`).
///  * صف اتشال على السيرفر (جهاز تاني حذفه) بيتشال من عندنا، وصف ضافه جهاز
///    تاني بينزل عندنا.
class Addresses extends ChangeNotifier {
  Addresses._({AddressesRemote? remote, String? prefsKey, bool? autoSync})
      : _remote = remote ?? const _ApiAddressesRemote(),
        _prefsKeyOverride = prefsKey,
        _autoSync = autoSync ?? true;

  static final Addresses instance = Addresses._();

  /// نسخة مستقلة بكاش منفصل، للاختبار (بتحاكي جهاز تاني).
  /// `autoSync: false` بيخلي الاختبار هو اللي يقرر إمتى يحصل التزامن.
  @visibleForTesting
  factory Addresses.test({
    AddressesRemote? remote,
    required String prefsKey,
    bool autoSync = false,
  }) =>
      Addresses._(remote: remote, prefsKey: prefsKey, autoSync: autoSync);

  static const String _prefsPrefix = 'td_addresses';

  /// أقل طول للعنوان، نفس الشرط اللي في إتمام الطلب.
  static const int minTextLength = 6;

  /// معرّفات محلية (لسه ما اترفعتش للسيرفر) بتبدأ بالبادئة دي.
  static const String _localIdPrefix = 'addr-';

  final AddressesRemote _remote;
  final String? _prefsKeyOverride;
  final bool _autoSync;

  /// مزامنة شغالة دلوقتي (عشان اللي بينادي يستناها بدل ما يبدأ واحدة تانية).
  Future<void>? _running;

  final List<SavedAddress> _items = [];
  final List<PendingAddressChange> _pending = [];
  String? _pendingDefaultId;

  String _prefsKey = '${_prefsPrefix}_guest';
  bool _serverReady = false;

  /// الافتراضي الأول، وبعدها الأحدث.
  List<SavedAddress> get all {
    final items = List<SavedAddress>.from(_items);
    items.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return List.unmodifiable(items);
  }

  int get count => _items.length;
  bool get isEmpty => _items.isEmpty;

  /// العناوين متزامنة مع الحساب؟
  bool get syncedWithAccount => _serverReady;

  /// فيه تغييرات لسه ما وصلتش للسيرفر؟
  bool get hasPendingChanges => _pending.isNotEmpty || _pendingDefaultId != null;

  /// العنوان الافتراضي، ولو مفيش افتراضي بيرجّع أول عنوان.
  SavedAddress? get defaultAddress {
    for (final item in _items) {
      if (item.isDefault) return item;
    }
    return _items.isEmpty ? null : _items.first;
  }

  SavedAddress? byId(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  bool _canSync() =>
      _prefsKeyOverride != null || Api.instance.isLoggedIn;

  /// بنقرأ المحفوظ على الجهاز للحساب الحالي.
  Future<void> restore() async {
    if (_prefsKeyOverride != null) {
      _prefsKey = _prefsKeyOverride;
    } else {
      final userId = Api.instance.userId;
      _prefsKey = userId == null || userId.isEmpty
          ? '${_prefsPrefix}_guest'
          : '${_prefsPrefix}_$userId';
    }
    _items.clear();
    _pending.clear();
    _pendingDefaultId = null;
    _serverReady = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw);
        // النسخة القديمة كانت ليستة عناوين بس.
        final rows = data is Map ? (data['items'] as List? ?? const []) : data;
        if (rows is List) {
          for (final row in rows) {
            if (row is Map) {
              final address =
                  SavedAddress.fromJson(Map<String, dynamic>.from(row));
              if (address.id.isNotEmpty && address.text.isNotEmpty) {
                _items.add(address);
              }
            }
          }
        }
        if (data is Map) {
          for (final row in (data['pending'] as List? ?? const [])) {
            if (row is Map) {
              _pending
                  .add(PendingAddressChange.fromJson(Map<String, dynamic>.from(row)));
            }
          }
          final pendingDefault = '${data['pending_default'] ?? ''}';
          _pendingDefaultId = pendingDefault.isEmpty ? null : pendingDefault;
        }
      }
    } catch (_) {
      // ملف محفوظ بايظ: بنبدأ من الأول بدل ما التطبيق يقع.
    }
    if (Api.instance.isLoggedIn && _prefsKeyOverride == null) {
      await _mergeGuestAddresses();
    }
    notifyListeners();
  }

  /// عناوين الضيف بتتنقل لحسابه أول ما يسجل دخول، مش بتتمسح.
  Future<void> _mergeGuestAddresses() async {
    const guestKey = '${_prefsPrefix}_guest';
    if (_prefsKey == guestKey) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(guestKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      final rows = data is Map ? (data['items'] as List? ?? const []) : data;
      if (rows is! List) return;
      var added = false;
      for (final row in rows) {
        if (row is! Map) continue;
        final address = SavedAddress.fromJson(Map<String, dynamic>.from(row));
        if (address.text.length < minTextLength) continue;
        if (_items.any((a) => a.text == address.text)) continue;
        final now = DateTime.now();
        final id = '$_localIdPrefix${now.microsecondsSinceEpoch}${_items.length}';
        _items.add(SavedAddress(
          id: id,
          label: address.label,
          text: address.text,
          lat: address.lat,
          lng: address.lng,
          isDefault: false,
          createdAt: now,
          updatedAt: now,
        ));
        _queue('add', id);
        added = true;
      }
      if (added) {
        await _saveLocal();
        unawaited(_syncQuietly());
      }
      await prefs.remove(guestKey);
    } catch (_) {
      // لو النقل فشل، عناوين الضيف بتفضل مكانها ومش بنكسر الشاشة.
    }
  }

  /// بيضيف عنوان جديد. بيرجّع null لو العنوان قصير أو فاضي.
  /// أول عنوان بيبقى افتراضي لوحده.
  Future<SavedAddress?> add({
    required String label,
    required String text,
    double? lat,
    double? lng,
    bool makeDefault = false,
  }) async {
    final cleanText = text.trim();
    if (cleanText.length < minTextLength) return null;
    final cleanLabel = label.trim().isEmpty ? 'عنوان' : label.trim();
    final isFirst = _items.isEmpty;
    final isDefault = makeDefault || isFirst;
    if (isDefault) _clearDefaults();
    final now = DateTime.now();
    final address = SavedAddress(
      id: '$_localIdPrefix${now.microsecondsSinceEpoch}',
      label: cleanLabel,
      text: cleanText,
      lat: lat,
      lng: lng,
      isDefault: isDefault,
      createdAt: now,
      updatedAt: now,
    );
    _items.insert(0, address);
    _queue('add', address.id);
    if (isDefault) _pendingDefaultId = address.id;
    notifyListeners();
    await _saveLocal();
    unawaited(_syncQuietly());
    return address;
  }

  /// بيعدّل عنوان موجود. بيرجّع false لو العنوان قصير أو مش موجود.
  Future<bool> update(
    String id, {
    String? label,
    String? text,
    double? lat,
    double? lng,
    bool clearPin = false,
  }) async {
    final index = _items.indexWhere((a) => a.id == id);
    if (index < 0) return false;
    final current = _items[index];
    final newText = (text ?? current.text).trim();
    if (newText.length < minTextLength) return false;
    final newLabel = (label ?? current.label).trim();
    _items[index] = SavedAddress(
      id: current.id,
      label: newLabel.isEmpty ? current.label : newLabel,
      text: newText,
      lat: clearPin ? null : (lat ?? current.lat),
      lng: clearPin ? null : (lng ?? current.lng),
      isDefault: current.isDefault,
      createdAt: current.createdAt,
      updatedAt: DateTime.now(),
      serverUpdatedAt: current.serverUpdatedAt,
    );
    _queue('update', id);
    notifyListeners();
    await _saveLocal();
    unawaited(_syncQuietly());
    return true;
  }

  /// بيشيل عنوان. لو كان هو الافتراضي، الأحدث اللي بعده بيبقى افتراضي.
  Future<void> remove(String id) async {
    final index = _items.indexWhere((a) => a.id == id);
    if (index < 0) return;
    final removed = _items.removeAt(index);
    if (removed.isDefault && _items.isNotEmpty) {
      final next = all.first;
      _items[_items.indexWhere((a) => a.id == next.id)] =
          next.copyWith(isDefault: true);
      _pendingDefaultId = next.id;
    }
    _pending.removeWhere((change) => change.id == id);
    if (!id.startsWith(_localIdPrefix)) {
      // الحذف بيتبعت للسيرفر بس لما العميل يحذف بنفسه.
      _pending.add(PendingAddressChange(
        op: 'delete',
        id: id,
        at: DateTime.now(),
        serverUpdatedAt: removed.serverUpdatedAt,
      ));
    }
    notifyListeners();
    await _saveLocal();
    unawaited(_syncQuietly());
  }

  /// بيخلي العنوان ده هو الافتراضي، وبيشيل الافتراضي عن الباقي.
  Future<void> setDefault(String id) async {
    final index = _items.indexWhere((a) => a.id == id);
    if (index < 0) return;
    _clearDefaults();
    _items[index] = _items[index].copyWith(isDefault: true);
    _pendingDefaultId = id;
    notifyListeners();
    await _saveLocal();
    unawaited(_syncQuietly());
  }

  /// بتزامن العناوين مع حساب العميل.
  Future<void> syncWithAccount() async {
    if (!_canSync()) return;
    final running = _running;
    if (running != null) {
      // بنستنى المزامنة الشغالة، ولو فيه تغييرات جديدة بعدها بنعمل واحدة كمان.
      await running;
      if (!hasPendingChanges) return;
    }
    final future = _runSync();
    _running = future;
    try {
      await future;
    } finally {
      if (identical(_running, future)) _running = null;
    }
  }

  Future<void> _runSync() async {
    try {
      var rows = await _remote.fetch();
      final pushed = await _pushPending(rows);
      // بنسحب الحالة تاني بس لو فعلاً رفعنا حاجة، عشان مفيش قراية زيادة
      // من غير لزوم مع كل تعديل صغير.
      if (pushed) {
        rows = await _remote.fetch();
      }
      _pullRows(rows);
      _serverReady = true;
      await _saveLocal();
    } catch (_) {
      // الجدول لسه مش متفعّل أو مفيش نت: بنكمل بالمحفوظ على الجهاز،
      // والتغييرات المعلّقة بتفضل مستنية.
      _serverReady = false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> _syncQuietly() async {
    if (!_autoSync || !_canSync()) return;
    await syncWithAccount();
  }

  /// بترفع التغييرات المحلية بالترتيب: إضافة، تعديل، حذف، وبعدين الافتراضي.
  Future<bool> _pushPending(List<Map<String, dynamic>> rows) async {
    var pushed = false;
    final serverById = <String, Map<String, dynamic>>{
      for (final row in rows)
        if ('${row['id'] ?? ''}'.isNotEmpty) '${row['id']}': row,
    };

    for (final change in List<PendingAddressChange>.from(_pending)) {
      if (change.op != 'add') continue;
      final local = byId(change.id);
      if (local == null) {
        _pending.remove(change);
        continue;
      }
      final row = await _remote.add(
        label: local.label,
        address: local.text,
        lat: local.lat,
        lng: local.lng,
      );
      if (row != null) {
        pushed = true;
        _replaceWithServerRow(change.id, row);
        serverById['${row['id']}'] = row;
      }
      _pending.remove(change);
    }

    for (final change in List<PendingAddressChange>.from(_pending)) {
      if (change.op != 'update') continue;
      final local = byId(change.id);
      if (local == null) {
        _pending.remove(change);
        continue;
      }
      final row = serverById[change.id];
      if (row == null) {
        _pending.remove(change);
        continue;
      }
      final serverUpdated = _date(row['updated_at']);
      final changedElsewhere = serverUpdated != null &&
          change.serverUpdatedAt != null &&
          serverUpdated.isAfter(change.serverUpdatedAt!);
      if (changedElsewhere &&
          serverUpdated.isAfter(change.at)) {
        // حد تاني عدّل الصف بعد آخر مزامنة، وتعديله أحدث من تعديلنا:
        // بناخد نسخته ونسيب تعديلنا.
        _applyServerRow(row);
        _pending.remove(change);
        continue;
      }
      final updated = await _remote.update(
        change.id,
        label: local.label,
        address: local.text,
        lat: local.lat,
        lng: local.lng,
      );
      if (updated != null) {
        pushed = true;
        _applyServerRow(updated);
        serverById[change.id] = updated;
      }
      _pending.remove(change);
    }

    for (final change in List<PendingAddressChange>.from(_pending)) {
      if (change.op != 'delete') continue;
      final row = serverById[change.id];
      if (row != null) {
        final serverUpdated = _date(row['updated_at']);
        final changedElsewhere = serverUpdated != null &&
            change.serverUpdatedAt != null &&
            serverUpdated.isAfter(change.serverUpdatedAt!);
        if (changedElsewhere && serverUpdated.isAfter(change.at)) {
          // حد عدّل الصف بعد ما حذفناه: بنرجّعه عندنا بدل ما نمسحه.
          _applyServerRow(row);
          _pending.remove(change);
          continue;
        }
        await _remote.delete(change.id);
        pushed = true;
        serverById.remove(change.id);
      }
      _pending.remove(change);
    }

    if (await _pushDefault(serverById)) pushed = true;
    return pushed;
  }

  /// الافتراضي: بنشيل الافتراضي عن الباقي الأول عشان الفهرس اللي بيسمح
  /// بعنوان افتراضي واحد ما يرفضش الطلب.
  Future<bool> _pushDefault(Map<String, Map<String, dynamic>> serverById) async {
    final wanted = _pendingDefaultId;
    if (wanted == null) return false;
    if (wanted.startsWith(_localIdPrefix)) return false; // هيترفع في المزامنة الجاية
    var pushed = false;
    for (final row in serverById.values) {
      final id = '${row['id'] ?? ''}';
      if (id.isEmpty || id == wanted) continue;
      if (row['is_default'] == true) {
        await _remote.setDefault(id, false);
        pushed = true;
      }
    }
    final wantedRow = serverById[wanted];
    if (wantedRow == null || wantedRow['is_default'] != true) {
      await _remote.setDefault(wanted, true);
      pushed = true;
    }
    _pendingDefaultId = null;
    return pushed;
  }

  /// بتسحب صفوف السيرفر: الجديد بينزل عندنا، والأحدث بيكسب، واللي اتشال
  /// على السيرفر بيتشال عندنا (لو مفيش عليه تغيير محلي معلّق).
  void _pullRows(List<Map<String, dynamic>> rows) {
    final serverIds = <String>{};
    for (final row in rows) {
      final id = '${row['id'] ?? ''}';
      if (id.isEmpty) continue;
      serverIds.add(id);
      final local = byId(id);
      if (local == null) {
        _applyServerRow(row);
        continue;
      }
      if (_hasPending(id)) continue;
      final serverUpdated = _date(row['updated_at']);
      final known = local.serverUpdatedAt;
      // لو الصف على السيرفر زي آخر مرة شفناه، مفيش حاجة جديدة تنزل.
      if (serverUpdated != null && known != null && !serverUpdated.isAfter(known)) {
        continue;
      }
      if (serverUpdated == null && known == null) continue;
      _applyServerRow(row);
    }

    // صفوف مش موجودة على السيرفر خلاص (اتشالت من جهاز تاني).
    final gone = [
      for (final address in _items)
        if (!address.id.startsWith(_localIdPrefix) &&
            !serverIds.contains(address.id))
          address.id,
    ];
    for (final id in gone) {
      _items.removeWhere((a) => a.id == id);
    }
    _ensureDefault();
  }

  bool _hasPending(String id) =>
      _pending.any((change) => change.id == id) || _pendingDefaultId == id;

  void _applyServerRow(Map<String, dynamic> row) {
    final id = '${row['id'] ?? ''}';
    if (id.isEmpty) return;
    final adopted = SavedAddress.fromRow(row);
    if (adopted.text.isEmpty) return;
    final index = _items.indexWhere((a) => a.id == id);
    // لو العميل مختار افتراضي محليًا ولسه ما اترفعش، بنحافظ على اختياره.
    final keepDefault = _pendingDefaultId != null;
    if (index < 0) {
      _items.add(adopted.copyWith(isDefault: keepDefault ? false : adopted.isDefault));
      return;
    }
    final local = _items[index];
    _items[index] = adopted.copyWith(
      isDefault: keepDefault ? local.isDefault : adopted.isDefault,
    );
  }

  /// بعد ما الصف المحلي يترفع، بنستبدل معرّفه بمعرّف السيرفر وبناخد وقته.
  void _replaceWithServerRow(String localId, Map<String, dynamic> row) {
    final index = _items.indexWhere((a) => a.id == localId);
    if (index < 0) return;
    final local = _items[index];
    final adopted = SavedAddress.fromRow(row);
    _items[index] = SavedAddress(
      id: adopted.id,
      label: local.label,
      text: local.text,
      lat: local.lat,
      lng: local.lng,
      isDefault: local.isDefault,
      createdAt: local.createdAt,
      updatedAt: adopted.updatedAt,
      serverUpdatedAt: adopted.serverUpdatedAt,
    );
    if (_pendingDefaultId == localId) _pendingDefaultId = adopted.id;
  }

  void _ensureDefault() {
    if (_items.isEmpty) {
      _pendingDefaultId = null;
      return;
    }
    if (_items.any((a) => a.isDefault)) return;
    _items[0] = _items[0].copyWith(isDefault: true);
  }

  void _queue(String op, String id) {
    final serverUpdatedAt = byId(id)?.serverUpdatedAt;
    _pending.removeWhere((change) => change.id == id);
    _pending.add(PendingAddressChange(
      op: op,
      id: id,
      at: DateTime.now(),
      serverUpdatedAt: serverUpdatedAt,
    ));
  }

  void _clearDefaults() {
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].isDefault) {
        _items[i] = _items[i].copyWith(isDefault: false);
      }
    }
  }

  DateTime? _date(Object? value) => DateTime.tryParse('${value ?? ''}');

  Future<void> _saveLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'items': [for (final address in _items) address.toJson()],
          'pending': [for (final change in _pending) change.toJson()],
          'pending_default': _pendingDefaultId,
        }),
      );
    } catch (_) {
      // الحفظ على الجهاز مش حرج؛ العناوين شغالة في الذاكرة برضه.
    }
  }
}
