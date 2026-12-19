import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../maps.dart';
import '../models/driver_track.dart';
import '../schedule.dart';
import '../models/order_item.dart';
import '../models/rated_orders.dart';
import '../theme.dart';
import 'order_chat_screen.dart';
import 'widgets/rate_store_dialog.dart';
import 'widgets/reorder_button.dart';

const _orange = Color(0xFFFF6B00);

const _statusLabels = <String, String>{
  'new': 'جديد',
  'prep': 'قيد التحضير',
  'way': 'في الطريق',
  'done': 'تم التسليم',
  'cancelled': 'ملغي',
};

const _stepLabels = <String, String>{
  'new': 'الطلب وصل للمتجر',
  'prep': 'المتجر قبل الطلب',
  'taken': 'المندوب استلمه',
  'way': 'في الطريق للعميل',
  'done': 'اتسلّم',
  'cancelled': 'اتلغى',
};

/// الوقت اللي العميل طلبه، جاهز للعرض. فاضي لو الطلب «دلوقتي».
String _requestedLabel(Map<String, dynamic> order) {
  final raw = order['requested_for'];
  if (raw is! String || raw.isEmpty) return '';
  final dt = DateTime.tryParse(raw);
  if (dt == null) return '';
  return requestedForLabel(dt.toLocal());
}

String _timeLabel(String? iso) {
  final dt = DateTime.tryParse(iso ?? '');
  if (dt == null) return '';
  final local = dt.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// طلبات العميل: كل طلب بحالته، وبيفتح تفاصيله بخطواته.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  static const int _pageSize = 20;

  List<Map<String, dynamic>> _orders = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;

  /// مؤشر آخر طلب اتشاف. null = مفيش صفحة بعدها.
  String? _cursor;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await Api.instance.ordersPage(limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _orders = page.rows;
        _cursor = page.nextCursor;
        _hasMore = page.hasMore && page.nextCursor != null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = arabicError(e);
      });
    }
  }

  /// بيجيب الصفحة اللي بعدها، عشان الطلبات القديمة متختفيش.
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page =
          await Api.instance.ordersPage(limit: _pageSize, before: _cursor);
      if (!mounted) return;
      final seen = _orders.map((o) => '${o['id'] ?? ''}').toSet();
      final added = [
        for (final row in page.rows)
          if (!seen.contains('${row['id'] ?? ''}')) row,
      ];
      setState(() {
        _orders = [..._orders, ...added];
        _cursor = page.nextCursor ?? _cursor;
        _hasMore = page.hasMore && page.nextCursor != null;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(arabicError(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildAppTheme(),
      child: Scaffold(
      appBar: AppBar(
        title: const Text('طلباتي'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _buildBody(),
    ));
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('جرب تاني')),
            ],
          ),
        ),
      );
    }
    if (_orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.receipt_long_outlined, size: 56, color: Colors.black26),
              const SizedBox(height: 12),
              const Text('لسه مطلبتش حاجة.',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text('اطلب من أي متجر وهتلاقي طلبك هنا بمجرد ما يتعمل.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _orders.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i >= _orders.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: OutlinedButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: _loadingMore
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('عرض طلبات أقدم'),
              ),
            );
          }
          final order = _orders[i];
          final status = '${order['status'] ?? ''}';
          return Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: AppElevation.cardBorder,
              boxShadow: AppElevation.card,
            ),
            child: Column(
              children: [
                ListTile(
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OrderTrackScreen(order: order),
                      ),
                    );
                    _load();
                  },
                  leading: const Icon(Icons.receipt_long, color: AppColors.primaryInk),
                  title: Text('${order['store_name'] ?? ''}'),
                  subtitle: Text(
                    '#${order['order_number'] ?? ''} · ${_timeLabel(order['created_at'] as String?)}'
                    '${_requestedLabel(order).isEmpty ? '' : ' · مجدول ${_requestedLabel(order)}'}',
                    style: AppText.caption,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.x2, vertical: 3),
                        decoration: BoxDecoration(
                          color: status == 'cancelled'
                              ? AppColors.danger.withValues(alpha: 0.10)
                              : (status == 'done'
                                  ? AppColors.success.withValues(alpha: 0.10)
                                  : AppColors.primarySoft),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              status == 'cancelled'
                                  ? Icons.close
                                  : (status == 'done'
                                      ? Icons.check_circle
                                      : Icons.local_shipping_outlined),
                              size: 12,
                              color: status == 'cancelled'
                                  ? AppColors.danger
                                  : (status == 'done'
                                      ? AppColors.success
                                      : AppColors.primaryInk),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _statusLabels[status] ?? status,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.4,
                                fontWeight: FontWeight.w700,
                                color: status == 'cancelled'
                                    ? AppColors.danger
                                    : (status == 'done'
                                        ? AppColors.success
                                        : AppColors.primaryInk),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('${order['total'] ?? 0} ج.م',
                          style: AppText.price.copyWith(fontSize: 14)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ReorderButton(order: order),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// تفاصيل طلب واحد: خطواته بالوقت، والإلغاء لو لسه جديد، والتقييم لو اتسلّم.
class OrderTrackScreen extends StatefulWidget {
  final Map<String, dynamic> order;

  const OrderTrackScreen({super.key, required this.order});

  @override
  State<OrderTrackScreen> createState() => _OrderTrackScreenState();
}

class _OrderTrackScreenState extends State<OrderTrackScreen> {
  late Map<String, dynamic> _order = widget.order;
  bool _busy = false;

  Timer? _trackTimer;

  @override
  void initState() {
    super.initState();
    // تقييم المندوب محفوظ على الجهاز، فبنحمّله قبل ما نقرر نعرض الزرار.
    RatedOrders.drivers.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
    // وهو في الطريق بس، بنسأل عن مكانه كل شوية من غير ما نزعّج العميل.
    _trackTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_status == 'way') _refresh();
    });
  }

  @override
  void dispose() {
    _trackTimer?.cancel();
    super.dispose();
  }

  String get _status => '${_order['status'] ?? ''}';

  List<Map<String, dynamic>> get _steps {
    final raw = _order['order_events'];
    final rows = <Map<String, dynamic>>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) rows.add(Map<String, dynamic>.from(e));
      }
    }
    rows.sort((a, b) => '${a['happened_at'] ?? ''}'
        .compareTo('${b['happened_at'] ?? ''}'));
    return rows;
  }


  /// صف واحد في الخط الزمني: دايرة بلون الحالة وخط واصل لحد الخطوة اللي بعدها.
  Widget _stepRow(Map<String, dynamic> step, bool isLast) {
    final cancelled = step['status'] == 'cancelled';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: cancelled ? AppColors.danger : AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(cancelled ? Icons.close : Icons.check,
                    size: 16,
                    color: cancelled ? Colors.white : AppColors.text),
              ),
              if (!isLast)
                Expanded(child: Container(width: 2, color: AppColors.line)),
            ],
          ),
          const SizedBox(width: AppSpace.x3),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : AppSpace.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _stepLabels['${step['status']}'] ?? '${step['status']}',
                    style: AppText.itemTitle,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _timeLabel(step['happened_at'] as String?),
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    try {
      // الطلب بمعرّفه: كان بيدوّر في آخر ١٠٠ طلب، فطلب أقدم من كده ما كانش
      // بيتحدّث. السياسات على السيرفر هي اللي بتحدد مين يقدر يقراه.
      final found = await Api.instance.orderById('${_order['id'] ?? ''}');
      if (!mounted || found == null) return;
      setState(() => _order = found);
    } catch (_) {
      // لو الشبكة وقعت، بنسيب البيانات القديمة زي ما هي.
    }
  }

  Future<void> _cancel() async {
    // بنسأل السبب قبل الإلغاء، والسيرفر بياخده مع الطلب.
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => const _CancelOrderDialog(),
    );
    if (reason == null) return;
    setState(() => _busy = true);
    try {
      await Api.instance.cancelOrder('${_order['id']}', reason: reason);
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إلغاء الطلب')),
      );
    } catch (e) {
      if (!mounted) return;
      final tooLate = e.toString().contains('too_late:');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tooLate
              ? 'المتجر قبل طلبك خلاص، فمش هينفع يتلغي من التطبيق.'
              : arabicError(e)),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rate() async {
    await showRateStoreDialog(
      context,
      storeName: '${_order['store_name'] ?? ''}',
      orderNumber: '${_order['order_number'] ?? ''}',
      onSubmit: (stars, comment) =>
          Api.instance.rateOrder('${_order['id']}', stars, comment),
    );
  }

  /// الطلب ليه مندوب ولسه شغال (أو اتسلّم): المحادثة مفتوحة.
  bool get _canChat {
    if ('${_order['driver_id'] ?? ''}'.isEmpty) return false;
    return const ['new', 'prep', 'way', 'done'].contains(_status);
  }

  void _openChat() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrderChatScreen(
          orderId: '${_order['id'] ?? ''}',
          orderNumber: '${_order['order_number'] ?? ''}',
        ),
      ),
    );
  }

  /// الطلب متسلّم وفيه مندوب، والعميل لسه مقيّمهوش.
  bool get _canRateDriver {
    if (_status != 'done') return false;
    if ('${_order['driver_id'] ?? ''}'.isEmpty) return false;
    return !RatedOrders.drivers.contains('${_order['id'] ?? ''}');
  }

  Future<void> _rateDriver() async {
    final stars = await showRateStoreDialog(
      context,
      storeName: 'المندوب',
      orderNumber: '${_order['order_number'] ?? ''}',
      title: 'إيه رأيك في المندوب؟',
      subtitle: 'طلب #${_order['order_number'] ?? ''} وصل. '
          'تقييمك بيساعدنا نبعت أحسن مندوبين.',
      onSubmit: (stars, comment) =>
          Api.instance.rateDriver('${_order['id']}', stars, comment),
    );
    if (stars != null && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return Theme(
      data: buildAppTheme(),
      child: Scaffold(
      appBar: AppBar(
        title: Text('طلب رقم ${_order['order_number'] ?? ''}'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (DriverTrack.fromOrder(_order) != null) ...[
            _DriverTrackCard(track: DriverTrack.fromOrder(_order)!),
            const SizedBox(height: AppSpace.cardGap),
          ],
          Container(
            padding: const EdgeInsets.all(AppSpace.x4),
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
                    Expanded(
                      child: Text('${_order['store_name'] ?? ''}',
                          style: AppText.screenTitle),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.x3, vertical: 4),
                      decoration: BoxDecoration(
                        color: _status == 'cancelled'
                            ? AppColors.danger.withValues(alpha: 0.10)
                            : (_status == 'done'
                                ? AppColors.success.withValues(alpha: 0.10)
                                : AppColors.primarySoft),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _status == 'cancelled'
                                ? Icons.close
                                : (_status == 'done'
                                    ? Icons.check_circle
                                    : Icons.local_shipping_outlined),
                            size: 14,
                            color: _status == 'cancelled'
                                ? AppColors.danger
                                : (_status == 'done'
                                    ? AppColors.success
                                    : AppColors.primaryInk),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _statusLabels[_status] ?? _status,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              fontWeight: FontWeight.w700,
                              color: _status == 'cancelled'
                                  ? AppColors.danger
                                  : (_status == 'done'
                                      ? AppColors.success
                                      : AppColors.primaryInk),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.x2),
                Text('الإجمالي ${_order['total'] ?? 0} ج.م',
                    style: AppText.bodyMuted),
                if (_requestedLabel(_order).isNotEmpty) ...[
                  const SizedBox(height: AppSpace.x2),
                  Row(
                    children: [
                      const Icon(Icons.schedule,
                          size: 15, color: AppColors.primaryInk),
                      const SizedBox(width: 6),
                      Text(
                        'التوصيل المطلوب: ${_requestedLabel(_order)}',
                        style: AppText.body.copyWith(
                            fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (orderItemsFrom(_order).isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('أصناف الطلب', style: AppText.sectionTitle),
            const SizedBox(height: 8),
            for (final item in orderItemsFrom(_order))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${item.name}${item.optionsLabel.isEmpty ? '' : ' (${item.optionsLabel})'} ×${item.qty}',
                              style: AppText.body),
                          if (item.noteLabel.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.edit_note,
                                      size: 14, color: AppColors.primaryInk),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(item.noteLabel,
                                        style: AppText.caption.copyWith(
                                            color: AppColors.primaryInk)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text('${money(item.price * item.qty)} ج.م',
                        style: AppText.price.copyWith(fontSize: 14)),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            ReorderButton(order: _order, filled: true),
          ],
          const SizedBox(height: 18),
          const Text('عنوان التوصيل', style: AppText.sectionTitle),
          const SizedBox(height: 8),
          _AddressCard(order: _order),
          const SizedBox(height: 18),
          const Text('خطوات الطلب', style: AppText.sectionTitle),
          const SizedBox(height: 10),
          for (var i = 0; i < steps.length; i++)
            _stepRow(steps[i], i == steps.length - 1),
          if (steps.isEmpty)
            const Text('مفيش خطوات مسجلة للطلب ده.',
                style: TextStyle(color: Colors.black45)),
          const SizedBox(height: 24),
          if (_status == 'prep' || _status == 'way')
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.inner),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, size: 18, color: AppColors.primaryInk),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'المتجر قبل طلبك، ومش هينفع يتلغي من التطبيق. '
                      'لو محتاج تعدّل حاجة كلم المتجر وهو بيحضّر الطلب.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: Colors.brown.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 24),
          if (_status == 'new')
            OutlinedButton.icon(
              onPressed: _busy ? null : _cancel,
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade600),
              icon: const Icon(Icons.close),
              label: const Text('إلغاء الطلب'),
            ),
          if (_canChat)
            OutlinedButton.icon(
              onPressed: _openChat,
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('محادثة المندوب'),
            ),
          if (_status == 'done')
            FilledButton.icon(
              onPressed: _rate,
              icon: const Icon(Icons.star_border),
              label: const Text('قيّم المتجر'),
            ),
          if (_canRateDriver) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _rateDriver,
              icon: const Icon(Icons.delivery_dining),
              label: const Text('قيّم المندوب'),
            ),
          ],
        ],
      ),
    ));
  }
}

/// نافذة سبب الإلغاء: سبب جاهز أو كتابة سبب، وبترجّع النص أو null.
class _CancelOrderDialog extends StatefulWidget {
  const _CancelOrderDialog();

  @override
  State<_CancelOrderDialog> createState() => _CancelOrderDialogState();
}

class _CancelOrderDialogState extends State<_CancelOrderDialog> {
  static const List<String> _reasons = [
    'غيرت رأيي',
    'طلبت بالغلط',
    'التأخير طويل',
    'مش محتاج الطلب دلوقتي',
  ];

  String? _picked;
  final TextEditingController _other = TextEditingController();

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _submit() {
    final text = (_picked == 'سبب تاني')
        ? _other.text.trim()
        : (_picked ?? '');
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إلغاء الطلب'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'الإلغاء متاح لحد ما المتجر يقبل الطلب بس. ليه بتلغي؟',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final reason in [..._reasons, 'سبب تاني'])
                  ChoiceChip(
                    label: Text(reason, style: const TextStyle(fontSize: 12.5)),
                    selected: _picked == reason,
                    onSelected: (_) => setState(() => _picked = reason),
                  ),
              ],
            ),
            if (_picked == 'سبب تاني') ...[
              const SizedBox(height: 10),
              TextField(
                controller: _other,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'اكتب السبب',
                  counterText: '',
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: _picked == null ? null : _submit,
          child: const Text('إلغاء الطلب'),
        ),
      ],
    );
  }
}

/// عنوان توصيل الطلب، ومعاه زر يفتح المكان في خرائط جوجل.
class _AddressCard extends StatelessWidget {
  final Map<String, dynamic> order;

  const _AddressCard({required this.order});

  @override
  Widget build(BuildContext context) {
    final address = '${order['address'] ?? ''}'.trim();
    final lat = asDouble(order['customer_lat']);
    final lng = asDouble(order['customer_lng']);
    if (address.isEmpty && (lat == null || lng == null)) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.all(AppSpace.x4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: AppElevation.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.location_on, size: 18, color: AppColors.primaryInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  address.isEmpty ? 'موقع الطلب على الخريطة' : address,
                  style: AppText.body,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.x3),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final opened = await openInMaps(lat: lat, lng: lng, query: address);
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('مش قادرين نفتح تطبيق الخرائط.')),
                  );
                }
              },
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text('افتح في خرائط جوجل'),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت «المندوب فين» في شاشة تتبع الطلب.
class _DriverTrackCard extends StatelessWidget {
  final DriverTrack track;

  const _DriverTrackCard({required this.track});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final fresh = track.isFreshAt(now);
    return Container(
      padding: const EdgeInsets.all(AppSpace.x4),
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
              const Icon(Icons.delivery_dining, color: AppColors.primaryInk),
              const SizedBox(width: AppSpace.x2),
              Expanded(
                child: Text('المندوب في الطريق',
                    style: AppText.sectionTitle.copyWith(fontSize: 16)),
              ),
              if (track.distanceLabelText != null)
                Text(track.distanceLabelText!,
                    style: AppText.price.copyWith(color: AppColors.primaryInk)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            fresh
                ? 'مكانه اتحدّث ${track.ageLabel(now)}'
                : 'آخر مكان معروف ${track.ageLabel(now)}، مش لحظي',
            style: AppText.caption,
          ),
          const SizedBox(height: AppSpace.x2),
          OutlinedButton.icon(
            onPressed: () => openInMaps(lat: track.lat, lng: track.lng),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('شوف مكانه على الخريطة'),
          ),
        ],
      ),
    );
  }
}
