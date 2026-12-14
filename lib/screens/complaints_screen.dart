import 'package:flutter/material.dart';

import '../api.dart';
import '../complaints.dart';
import '../theme.dart';

/// شكاوى العميل: بيشوف شكاويه وحالتها ورد المتجر، وبيفتح شكوى جديدة على
/// أي طلب من طلباته.
class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key});

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  static const Color _orange = Color(0xFFFF6B00);

  List<Complaint> _rows = [];
  bool _loading = true;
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
      final rows = await ComplaintsApi.mine();
      if (!mounted) return;
      setState(() {
        _rows = rows;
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

  Future<void> _newComplaint() async {
    final filed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _NewComplaintSheet(),
    );
    if (filed == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('وصلتنا شكوتك. المتجر هيرد عليها وهتلاقي الرد هنا.'),
        ),
      );
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الشكاوى'),
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newComplaint,
        backgroundColor: _orange,
        foregroundColor: AppColors.text,
        icon: const Icon(Icons.report_problem_outlined),
        label: const Text('شكوى جديدة'),
      ),
      body: _body(),
    );
  }

  Widget _body() {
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
              const Icon(Icons.wifi_off, size: 40, color: Colors.grey),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('جرب تاني')),
            ],
          ),
        ),
      );
    }
    if (_rows.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.forum_outlined, size: 44, color: Colors.grey),
              SizedBox(height: 12),
              Text(
                'مفيش شكاوى.',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                'لو حصلت مشكلة في طلب، افتح شكوى من هنا والمتجر هيرد عليك.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        itemCount: _rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _card(_rows[index]),
      ),
    );
  }

  Widget _card(Complaint c) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEFEFEF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.subject,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              _stateChip(c.state),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _metaLine(c),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          if (c.body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(c.body, style: const TextStyle(fontSize: 14, height: 1.5)),
          ],
          if (c.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6EE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('ملاحظة: ${c.note}',
                  style: const TextStyle(fontSize: 13)),
            ),
          ],
          if (c.replies.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final reply in c.replies) _replyBubble(reply),
          ] else if (c.answered) ...[
            const SizedBox(height: 10),
            const Text(
              'المتجر شاف الشكوى وبيتابعها. الرد بيظهر هنا أول ما يتكتب.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  Widget _replyBubble(ComplaintReply reply) {
    final fromStore = reply.authorRole != 'customer';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: fromStore ? const Color(0xFFF1F7F1) : const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${reply.authorLabel} · ${_shortDate(reply.at)}',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          Text(reply.body, style: const TextStyle(fontSize: 13.5, height: 1.5)),
        ],
      ),
    );
  }

  Widget _stateChip(String state) {
    final colors = <String, Color>{
      'new': const Color(0xFFFF6B00),
      'in_progress': const Color(0xFF1976D2),
      'resolved': const Color(0xFF2E7D32),
      'rejected': const Color(0xFF9E9E9E),
    };
    final color = colors[state] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        complaintStateLabel(state),
        style:
            TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  String _metaLine(Complaint c) {
    final parts = <String>[];
    if (c.storeName.isNotEmpty) parts.add(c.storeName);
    if (c.orderNumber.isNotEmpty) parts.add('#${c.orderNumber}');
    final when = _shortDate(c.createdAt);
    if (when.isNotEmpty) parts.add(when);
    return parts.join(' · ');
  }

  static String _shortDate(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$d/$m $h:$min';
  }
}

/// شيت فتح شكوى جديدة: اختار الطلب، اكتب العنوان والتفاصيل.
class _NewComplaintSheet extends StatefulWidget {
  const _NewComplaintSheet();

  @override
  State<_NewComplaintSheet> createState() => _NewComplaintSheetState();
}

class _NewComplaintSheetState extends State<_NewComplaintSheet> {
  final _subject = TextEditingController();
  final _body = TextEditingController();

  List<Map<String, dynamic>> _orders = [];
  String? _orderId;
  bool _loadingOrders = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    try {
      final rows = await Api.instance.myOrders(limit: 30);
      if (!mounted) return;
      setState(() {
        _orders = rows;
        _orderId = rows.isEmpty ? null : '${rows.first['id']}';
        _loadingOrders = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingOrders = false;
        _error = arabicError(e);
      });
    }
  }

  Future<void> _submit() async {
    final subject = _subject.text.trim();
    if (subject.length < 3) {
      setState(() => _error = 'اكتب عنوان للشكوى ٣ حروف على الأقل.');
      return;
    }
    if (_orderId == null) {
      setState(() => _error = 'اختار الطلب اللي فيه المشكلة.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ComplaintsApi.file(
        orderId: _orderId!,
        subject: subject,
        body: _body.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = arabicError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'شكوى جديدة',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'الشكوى بتروح لصاحب المتجر، والرد بيظهر في الشاشة دي.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 14),
          if (_loadingOrders)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(),
            )
          else if (_orders.isEmpty)
            const Text(
              'مفيش طلبات تفتح عليها شكوى. الشكوى بتبقى على طلب عملته.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            )
          else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'الطلب',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _orderId,
                  isExpanded: true,
                  isDense: true,
                  items: [
                    for (final order in _orders)
                      DropdownMenuItem<String>(
                        value: '${order['id']}',
                        child: Text(
                          _orderLabel(order),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _orderId = value),
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _subject,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'عنوان الشكوى',
              hintText: 'مثال: الطلب وصل ناقص',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _body,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'التفاصيل (اختياري)',
              hintText: 'اكتب اللي حصل بالتفصيل',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red, fontSize: 13),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sending || _orders.isEmpty ? null : _submit,
            child: _sending
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.text),
                  )
                : const Text('ابعت الشكوى'),
          ),
        ],
      ),
    );
  }

  static String _orderLabel(Map<String, dynamic> order) {
    final parts = <String>[];
    final number = '${order['order_number'] ?? ''}';
    if (number.isNotEmpty) parts.add('#$number');
    final store = '${order['store_name'] ?? ''}';
    if (store.isNotEmpty) parts.add(store);
    final at = DateTime.tryParse('${order['created_at'] ?? ''}');
    if (at != null) {
      final local = at.toLocal();
      parts.add('${local.day.toString().padLeft(2, '0')}/'
          '${local.month.toString().padLeft(2, '0')}');
    }
    return parts.isEmpty ? 'طلب' : parts.join(' · ');
  }
}
