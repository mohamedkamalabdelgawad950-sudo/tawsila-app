import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api.dart';
import 'auth_extra.dart';

/// رد على شكوى، من المتجر أو من الإدارة.
class ComplaintReply {
  final String authorRole;
  final String body;
  final DateTime? at;

  const ComplaintReply({
    required this.authorRole,
    required this.body,
    this.at,
  });

  String get authorLabel {
    switch (authorRole) {
      case 'admin':
        return 'إدارة توصيلة';
      case 'merchant':
        return 'المتجر';
      default:
        return 'العميل';
    }
  }
}

/// شكوى زي ما العميل بيشوفها.
class Complaint {
  final String id;
  final String subject;
  final String body;
  final String state;
  final String note;
  final String orderNumber;
  final String storeName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<ComplaintReply> replies;

  const Complaint({
    required this.id,
    required this.subject,
    required this.body,
    required this.state,
    required this.note,
    required this.orderNumber,
    required this.storeName,
    required this.createdAt,
    required this.updatedAt,
    required this.replies,
  });

  /// المتجر أو الإدارة اشتغلوا عليها (مش لسه جديدة).
  bool get answered => state == 'in_progress' || state == 'resolved';
}

String complaintStateLabel(String state) {
  switch (state) {
    case 'new':
      return 'جديدة';
    case 'in_progress':
      return 'بتتحل';
    case 'resolved':
      return 'اتحلت';
    case 'rejected':
      return 'مرفوضة';
    default:
      return state;
  }
}

/// الشكاوى: العميل بيفتح شكوى على طلب من طلباته، وبعدها بيشوف حالة الشكوى
/// ورد المتجر عليها. الإنشاء والرد كله على السيرفر في دالة complaint_file،
/// فالشكل اللي بيتكتب هنا هو نفس اللي صندوق المتجر بيقراه.
class ComplaintsApi {
  ComplaintsApi._();

  static const Duration _timeout = Duration(seconds: 25);

  static Future<Map<String, String>> _headers() async {
    final token = await AuthExtra.token();
    if (token == null || token.isEmpty) {
      throw ApiException('لازم تسجل دخول الأول.', code: 'not_authenticated');
    }
    return {
      'apikey': Api.anonKey,
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  static dynamic _body(http.Response res) {
    final text = utf8.decode(res.bodyBytes);
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } catch (_) {
      return text;
    }
  }

  static Never _fail(http.Response res) {
    final data = _body(res);
    var message = 'http ${res.statusCode}';
    if (data is Map) {
      final raw = '${data['message'] ?? data['msg'] ?? data['error'] ?? ''}';
      if (raw.isNotEmpty) message = raw;
    }
    throw ApiException(_arabicComplaintError(message),
        status: res.statusCode, code: message);
  }

  static String _arabicComplaintError(String code) {
    switch (code) {
      case 'subject_too_short':
        return 'اكتب عنوان للشكوى ٣ حروف على الأقل.';
      case 'order_not_found':
        return 'مش لاقيين الطلب ده في طلباتك. جرّب تختار طلب تاني.';
      case 'not_signed_in':
      case 'not_authenticated':
        return 'لازم تسجل دخول الأول.';
      case 'empty_reply':
        return 'اكتب نص الرد الأول.';
      default:
        return 'مش عارفين نكمل الشكوى دلوقتي. جرّب تاني.';
    }
  }

  /// شكاوى العميل من الأحدث للأقدم، ومعاها ردود المتجر اللي مسموح بيها.
  static Future<List<Complaint>> mine({int limit = 50}) async {
    final headers = await _headers();
    final uri = Uri.parse('${Api.base}/rest/v1/complaints').replace(
      queryParameters: {
        'select': 'id,created_at,updated_at,subject,body,state,note,'
            'order_id,store_id',
        'order': 'created_at.desc',
        'limit': '$limit',
      },
    );
    final res = await http.get(uri, headers: headers).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) _fail(res);
    final rows = _body(res);
    if (rows is! List) return const [];

    final complaints = <Complaint>[];
    final orderIds = <String>{};
    final storeIds = <String>{};
    final ids = <String>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final id = '${row['id'] ?? ''}';
      if (id.isEmpty) continue;
      ids.add(id);
      final orderId = '${row['order_id'] ?? ''}';
      if (orderId.isNotEmpty) orderIds.add(orderId);
      final storeId = '${row['store_id'] ?? ''}';
      if (storeId.isNotEmpty) storeIds.add(storeId);
    }

    final orderNumbers = await _orderNumbers(headers, orderIds);
    final storeNames = await _storeNames(headers, storeIds);
    final replies = await _replies(headers, ids);

    for (final row in rows) {
      if (row is! Map) continue;
      final id = '${row['id'] ?? ''}';
      if (id.isEmpty) continue;
      complaints.add(Complaint(
        id: id,
        subject: '${row['subject'] ?? ''}',
        body: '${row['body'] ?? ''}',
        state: '${row['state'] ?? 'new'}',
        note: '${row['note'] ?? ''}',
        orderNumber: orderNumbers['${row['order_id'] ?? ''}'] ?? '',
        storeName: storeNames['${row['store_id'] ?? ''}'] ?? '',
        createdAt: DateTime.tryParse('${row['created_at'] ?? ''}'),
        updatedAt: DateTime.tryParse('${row['updated_at'] ?? ''}'),
        replies: replies[id] ?? const <ComplaintReply>[],
      ));
    }
    return complaints;
  }

  static Future<Map<String, String>> _orderNumbers(
    Map<String, String> headers,
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    try {
      final uri = Uri.parse('${Api.base}/rest/v1/orders').replace(
        queryParameters: {
          'select': 'id,order_number',
          'id': 'in.(${ids.join(',')})',
        },
      );
      final res = await http.get(uri, headers: headers).timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return const {};
      final rows = _body(res);
      if (rows is! List) return const {};
      return {
        for (final row in rows)
          if (row is Map) '${row['id']}': '${row['order_number'] ?? ''}',
      };
    } catch (_) {
      return const {};
    }
  }

  static Future<Map<String, String>> _storeNames(
    Map<String, String> headers,
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    try {
      final uri = Uri.parse('${Api.base}/rest/v1/stores').replace(
        queryParameters: {
          'select': 'id,name',
          'id': 'in.(${ids.join(',')})',
        },
      );
      final res = await http.get(uri, headers: headers).timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return const {};
      final rows = _body(res);
      if (rows is! List) return const {};
      return {
        for (final row in rows)
          if (row is Map) '${row['id']}': '${row['name'] ?? ''}',
      };
    } catch (_) {
      return const {};
    }
  }

  /// الردود المسموح بيها للعميل. لو الصلاحيات مش سامحة بترجع فاضية،
  /// فالشاشة بتعتمد على حالة الشكوى نفسها إن المتجر رد ولا لأ.
  static Future<Map<String, List<ComplaintReply>>> _replies(
    Map<String, String> headers,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    try {
      final uri = Uri.parse('${Api.base}/rest/v1/complaint_replies').replace(
        queryParameters: {
          'select': 'complaint_id,author_role,body,created_at',
          'complaint_id': 'in.(${ids.join(',')})',
          'order': 'created_at.asc',
        },
      );
      final res = await http.get(uri, headers: headers).timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return const {};
      final rows = _body(res);
      if (rows is! List) return const {};
      final out = <String, List<ComplaintReply>>{};
      for (final row in rows) {
        if (row is! Map) continue;
        final key = '${row['complaint_id'] ?? ''}';
        if (key.isEmpty) continue;
        (out[key] ??= []).add(ComplaintReply(
          authorRole: '${row['author_role'] ?? ''}',
          body: '${row['body'] ?? ''}',
          at: DateTime.tryParse('${row['created_at'] ?? ''}'),
        ));
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  /// فتح شكوى على طلب من طلبات العميل. بيرجع معرّف الشكوى.
  static Future<String> file({
    required String orderId,
    required String subject,
    required String body,
  }) async {
    final headers = await _headers();
    final res = await http
        .post(
          Uri.parse('${Api.base}/rest/v1/rpc/complaint_file'),
          headers: headers,
          body: jsonEncode({
            'p_order_id': orderId,
            'p_subject': subject,
            'p_body': body,
          }),
        )
        .timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) _fail(res);
    final data = _body(res);
    final id = data is String ? data : '${data ?? ''}';
    if (id.isEmpty) {
      throw ApiException('الشكوى ماتسجلتش. جرّب تاني.', code: 'file_failed');
    }
    return id;
  }
}
