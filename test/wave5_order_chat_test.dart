import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/models/order_chat.dart';

void main() {
  test('محادثة فاضية: مفيش رسايل ومفيش إرسال', () {
    final chat = OrderChat.fromPayload({'driver_assigned': false, 'status': 'new', 'messages': []});
    expect(chat.messages, isEmpty);
    expect(chat.canSend, isFalse);
  });

  test('الرسايل بتتقرا بترتيبها ومع اتجاهها', () {
    final chat = OrderChat.fromPayload({
      'driver_assigned': true,
      'status': 'way',
      'messages': [
        {'id': 'a', 'body': 'أنا على الطريق', 'from_me': false, 'at': '2026-12-17T06:00:00Z'},
        {'id': 'b', 'body': 'خليك عند البوابة', 'from_me': true, 'at': '2026-12-17T06:01:00Z'},
      ],
    });
    expect(chat.messages.length, 2);
    expect(chat.messages.first.body, 'أنا على الطريق');
    expect(chat.messages.first.fromMe, isFalse);
    expect(chat.messages.last.fromMe, isTrue);
    expect(chat.canSend, isTrue);
  });

  test('طلب ملغي أو مرفوض: المحادثة مقفولة', () {
    for (final status in ['cancelled', 'rejected', '']) {
      final chat = OrderChat.fromPayload({'driver_assigned': true, 'status': status, 'messages': []});
      expect(chat.canSend, isFalse, reason: status);
    }
  });

  test('من غير مندوب: المحادثة مقفولة حتى لو الطلب شغال', () {
    final chat = OrderChat.fromPayload({'driver_assigned': false, 'status': 'prep', 'messages': []});
    expect(chat.canSend, isFalse);
  });

  test('رد غريب من السيرفر مبيوقعش الشاشة', () {
    expect(OrderChat.fromPayload(null).messages, isEmpty);
    expect(OrderChat.fromPayload('نص مش خريطة').messages, isEmpty);
    expect(OrderChat.fromPayload({'messages': 'مش ليستة'}).messages, isEmpty);
    expect(OrderChat.fromPayload({'messages': [null, 5, {'body': 'تمام'}]}).messages.length, 1);
  });
}
