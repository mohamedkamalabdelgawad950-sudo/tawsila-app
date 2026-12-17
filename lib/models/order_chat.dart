/// رسالة واحدة في محادثة الطلب.
///
/// مفيش فيها أي بيانات عن صاحبها غير إنها منه هو ولا من الطرف التاني:
/// ده اللي بيخلي المحادثة بديل لتبادل الأرقام.
class OrderMessage {
  final String id;
  final String body;
  final bool fromMe;
  final DateTime? at;

  const OrderMessage({
    required this.id,
    required this.body,
    required this.fromMe,
    this.at,
  });

  factory OrderMessage.fromRow(Map<String, dynamic> row) => OrderMessage(
        id: '${row['id'] ?? ''}',
        body: '${row['body'] ?? ''}',
        fromMe: row['from_me'] == true,
        at: DateTime.tryParse('${row['at'] ?? ''}'),
      );
}

/// محادثة الطلب زي ما الدالة على السيرفر بترجّعها.
class OrderChat {
  /// المندوب اتسند على الطلب؟ قبل كده مفيش حد تاني في المحادثة.
  final bool driverAssigned;
  final String status;
  final List<OrderMessage> messages;

  const OrderChat({
    this.driverAssigned = false,
    this.status = '',
    this.messages = const [],
  });

  static const OrderChat empty = OrderChat();

  /// المحادثة مفتوحة طول ما الطلب شغال.
  bool get canSend =>
      driverAssigned && const ['new', 'prep', 'way', 'done'].contains(status);

  factory OrderChat.fromPayload(dynamic data) {
    final map = data is Map ? Map<String, dynamic>.from(data) : const {};
    final raw = map['messages'];
    final rows = <Map<String, dynamic>>[];
    if (raw is List) {
      for (final m in raw) {
        if (m is Map) rows.add(Map<String, dynamic>.from(m));
      }
    }
    return OrderChat(
      driverAssigned: map['driver_assigned'] == true,
      status: '${map['status'] ?? ''}',
      messages: [for (final r in rows) OrderMessage.fromRow(r)],
    );
  }
}
