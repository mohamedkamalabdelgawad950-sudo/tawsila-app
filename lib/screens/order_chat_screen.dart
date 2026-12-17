import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../models/order_chat.dart';
import '../theme.dart';

/// محادثة الطلب مع المندوب.
///
/// كل اللي بيتبعت هنا بيمشي على السيرفر مربوط بالطلب، والطرفين بس هما اللي
/// بيشوفوه. مفيش رقم تليفون في الشاشة دي ولا في الرسايل، وده المقصود:
/// العميل يقدر يتكلم من غير ما رقمه يبان للمندوب، والعكس.
class OrderChatScreen extends StatefulWidget {
  final String orderId;
  final String orderNumber;

  const OrderChatScreen({
    super.key,
    required this.orderId,
    required this.orderNumber,
  });

  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();

  OrderChat _chat = OrderChat.empty;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _poll;

  /// كل قد إيه بنسأل عن رسايل جديدة. المحادثة مش لحظية عن قصد: طلب واحد
  /// كل خمس ثواني كفاية لطلب توصيل، وأخف بكتير من فتح اتصال دائم.
  static const Duration _pollEvery = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(_pollEvery, (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final chat = await Api.instance.orderChat(widget.orderId);
      if (!mounted) return;
      final hadMessages = _chat.messages.length;
      setState(() {
        _chat = chat;
        _loading = false;
        _error = null;
      });
      if (chat.messages.length != hadMessages) _scrollToEnd();
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _loading = false;
        _error = arabicError(e);
      });
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await Api.instance.sendOrderMessage(widget.orderId, body);
      _text.clear();
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = arabicError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildAppTheme(),
      child: Scaffold(
        appBar: AppBar(
          title: Text('محادثة الطلب #${widget.orderNumber}'),
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.text,
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_loading)
                const Expanded(child: Center(child: CircularProgressIndicator()))
              else ...[
                Expanded(child: _messages()),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
                    child: Text(_error!,
                        style: AppText.caption
                            .copyWith(color: AppColors.danger)),
                  ),
                _composer(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _messages() {
    if (_chat.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.page),
          child: Text(
            _chat.driverAssigned
                ? 'مفيش رسايل لسه. لو محتاج تقول للمندوب حاجة، اكتب هنا بدل ما تدي حد رقمك.'
                : 'المحادثة بتفتح لما مندوب يستلم طلبك.',
            textAlign: TextAlign.center,
            style: AppText.bodyMuted,
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(AppSpace.page),
      itemCount: _chat.messages.length,
      itemBuilder: (_, i) => _bubble(_chat.messages[i]),
    );
  }

  Widget _bubble(OrderMessage m) {
    final mine = m.fromMe;
    return Align(
      alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpace.x2),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.x3, vertical: AppSpace.x2),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: mine ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.inner),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            Text(m.body, style: AppText.body),
            if (m.at != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(_time(m.at!), style: AppText.caption),
              ),
          ],
        ),
      ),
    );
  }

  String _time(DateTime at) {
    final local = at.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _composer() {
    final enabled = _chat.canSend && !_sending;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.page, AppSpace.x2, AppSpace.page, AppSpace.x3),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              enabled: enabled,
              maxLength: 500,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: _chat.canSend
                    ? 'اكتب رسالتك للمندوب'
                    : 'المحادثة مقفولة على الطلب ده',
                counterText: '',
              ),
            ),
          ),
          const SizedBox(width: AppSpace.x2),
          IconButton.filled(
            onPressed: enabled ? _send : null,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            tooltip: 'إرسال',
          ),
        ],
      ),
    );
  }
}
