// ============================================================
// return_status_screen.dart
// One return / refund request with its status history, refund
// summary and the buyer actions the server allows
// (cancel, add tracking, escalate, confirm refund, accept rejection).
// Returns true to the order page when anything changed.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';

class _N {
  static const primary = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const amber = Color(0xFFFABC4D);
  static const danger = Color(0xFFB3261E);
  static const success = Color(0xFF2F855A);

  static const serifFamily = 'PlayfairDisplay';
  static const sansFamily = 'PlusJakartaSans';
}

TextStyle _serif({
  double size = 18,
  FontWeight weight = FontWeight.w600,
  Color color = _N.primary,
}) =>
    TextStyle(
      fontFamily: _N.serifFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );

TextStyle _sans({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _N.onSurface,
  double? height,
}) =>
    TextStyle(
      fontFamily: _N.sansFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

String _money(Object? value) {
  final amount = (value as num?)?.toDouble() ?? 0;
  final parts = amount.toStringAsFixed(2).split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '₱$whole.${parts.last}';
}

class BuyerReturnStatusScreen extends StatefulWidget {
  const BuyerReturnStatusScreen({super.key, required this.returnId});

  final int returnId;

  @override
  State<BuyerReturnStatusScreen> createState() =>
      _BuyerReturnStatusScreenState();
}

class _BuyerReturnStatusScreenState extends State<BuyerReturnStatusScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _busy = false;
  bool _changed = false;
  String? _error;

  Map<String, dynamic> get _actions {
    final actions = _data?['actions'];
    return actions is Map ? Map<String, dynamic>.from(actions) : const {};
  }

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
      final data = await BuyerApi.instance.returnDetail(widget.returnId);
      if (!mounted) return;
      setState(() {
        _data = data['return'] is Map
            ? Map<String, dynamic>.from(data['return'] as Map)
            : null;
        _loading = false;
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load this return. Check your connection.';
      });
    }
  }

  Future<void> _run(
    String label,
    Future<Map<String, dynamic>> Function() action, {
    bool popOnSuccess = false,
  }) async {
    setState(() => _busy = true);

    try {
      final response = await action();
      if (!mounted) return;

      final updated = response['return'];
      setState(() {
        _busy = false;
        _changed = true;
        if (updated is Map) {
          _data = Map<String, dynamic>.from(updated);
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(response['message']?.toString() ?? label),
          backgroundColor: _N.primary,
        ),
      );

      if (popOnSuccess) Navigator.pop(context, true);
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Could not complete that action. Check your connection.');
    }
  }

  Future<void> _cancel() async {
    final confirmed = await _confirm(
      title: 'Cancel this return?',
      message: 'The seller will stop processing this request. You can open a '
          'new request while the return window is still open.',
      confirmLabel: 'Cancel Return',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;

    await _run('Request cancelled',
        () => BuyerApi.instance.returnAction(widget.returnId, 'cancel'),
        popOnSuccess: true);
  }

  Future<void> _acceptRejection() async {
    final confirmed = await _confirm(
      title: "Accept the seller's decision?",
      message: 'This closes the return request. Contact support if you '
          'believe the decision is wrong.',
      confirmLabel: 'Accept Decision',
    );
    if (confirmed != true || !mounted) return;

    await _run('Decision accepted',
        () => BuyerApi.instance.returnAction(widget.returnId, 'accept-rejection'),
        popOnSuccess: true);
  }

  Future<void> _confirmRefund() async {
    final confirmed = await _confirm(
      title: 'Refund received?',
      message: 'Confirm only after the refund has arrived in your account.',
      confirmLabel: 'Yes, Refund Received',
    );
    if (confirmed != true || !mounted) return;

    await _run('Refund confirmed',
        () => BuyerApi.instance.returnAction(widget.returnId, 'confirm-refund'),
        popOnSuccess: true);
  }

  Future<void> _escalate() async {
    final noteCtrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Escalate to support',
            style: _serif(size: 17, color: _N.onSurface)),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          maxLength: 300,
          style: _sans(size: 13),
          decoration: const InputDecoration(
            hintText: 'Why should support step in? (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, noteCtrl.text.trim()),
            child: const Text('Escalate'),
          ),
        ],
      ),
    );
    noteCtrl.dispose();

    if (note == null || !mounted) return;

    await _run(
      'Request escalated',
      () => BuyerApi.instance
          .returnAction(widget.returnId, 'escalate', body: {'note': note}),
    );
  }

  Future<void> _addTracking() async {
    final courierCtrl = TextEditingController();
    final numberCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Add return tracking',
            style: _serif(size: 17, color: _N.onSurface)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: courierCtrl,
              style: _sans(size: 13),
              decoration: const InputDecoration(
                labelText: 'Courier',
                hintText: 'J&T, LBC, Flash…',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: numberCtrl,
              style: _sans(size: 13),
              decoration:
                  const InputDecoration(labelText: 'Tracking number'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    final courier = courierCtrl.text.trim();
    final number = numberCtrl.text.trim();
    courierCtrl.dispose();
    numberCtrl.dispose();

    if (submitted != true || !mounted) return;
    if (courier.isEmpty || number.isEmpty) {
      _snack('Enter both the courier and the tracking number.');
      return;
    }

    await _run(
      'Tracking saved',
      () => BuyerApi.instance.returnAction(
        widget.returnId,
        'tracking',
        body: {'courier': courier, 'tracking_number': number},
      ),
    );
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title, style: _serif(size: 17, color: _N.onSurface)),
        content: Text(message,
            style: _sans(size: 12.5, color: _N.outline, height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Request'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: _N.danger)
                : null,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: _N.danger),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _N.primary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context, _changed),
        ),
        title: Text('Return Status', style: _serif(size: 19)),
      ),
      body: _buildBody(),
      bottomNavigationBar: const BuyerNavBar(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _N.primary),
      );
    }

    final data = _data;
    if (data == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          const Icon(Icons.cloud_off_rounded, size: 42, color: _N.secondary),
          const SizedBox(height: 12),
          Text('Return could not load',
              textAlign: TextAlign.center, style: _serif(size: 18)),
          const SizedBox(height: 6),
          Text(_error ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: _sans(size: 12, color: _N.outline)),
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ),
        ],
      );
    }

    return RefreshIndicator(
      color: _N.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _buildHeaderCard(data),
          const SizedBox(height: 14),
          _buildProgressCard(data),
          const SizedBox(height: 14),
          _buildDetailsCard(data),
          if (_hasText(data['rejection_reason'])) ...[
            const SizedBox(height: 14),
            _buildNoteCard(
              title: 'Seller rejection reason',
              body: data['rejection_reason'].toString(),
              color: _N.danger,
            ),
          ],
          if (_hasText(data['seller_message'])) ...[
            const SizedBox(height: 14),
            _buildNoteCard(
              title: 'Message from the seller',
              body: data['seller_message'].toString(),
              color: _N.secondary,
            ),
          ],
          if (data['tracking'] is Map) ...[
            const SizedBox(height: 14),
            _buildTrackingCard(data),
          ],
          const SizedBox(height: 18),
          ..._buildActions(),
        ],
      ),
    );
  }

  bool _hasText(Object? value) => value != null && value.toString().trim().isNotEmpty;

  Widget _buildHeaderCard(Map<String, dynamic> data) {
    final status = (data['status'] ?? '').toString();
    final statusLabel = (data['status_label'] ?? status).toString();
    final color = _statusColor(status);
    final image = data['product_image'];
    final name = (data['product_name'] ?? 'Product').toString();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 62,
                  height: 62,
                  child: BuyerProductImage(
                    url: image,
                    label: name,
                    iconSize: 22,
                    backgroundColor: _N.sageWash,
                    placeholderColor: _N.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _sans(size: 13.5, weight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      (data['request_number'] ?? '').toString(),
                      style: _sans(size: 11, color: _N.outline),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              statusLabel.toUpperCase(),
              style: _sans(
                size: 10,
                weight: FontWeight.w700,
                color: color,
              ).copyWith(letterSpacing: 0.7),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('Refund total',
                    style: _sans(size: 12, color: _N.outline)),
              ),
              Text(
                _money(data['total_refund']),
                style: _sans(
                  size: 16,
                  weight: FontWeight.w700,
                  color: _N.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgressCard(Map<String, dynamic> data) {
    final history = data['history'];
    final rows = [
      for (final row in (history is List ? history : const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];

    if (rows.isEmpty) return const SizedBox.shrink();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Progress', style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (var i = 0; i < rows.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == rows.length - 1
                              ? _N.primary
                              : _N.secondary,
                        ),
                      ),
                      if (i < rows.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            color: _N.outlineVariant,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                          bottom: i < rows.length - 1 ? 14 : 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (rows[i]['label'] ?? '').toString(),
                            style: _sans(
                              size: 12.5,
                              weight: i == rows.length - 1
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: i == rows.length - 1
                                  ? _N.primary
                                  : _N.onSurface,
                            ),
                          ),
                          if (_hasText(rows[i]['date']))
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                rows[i]['date'].toString(),
                                style:
                                    _sans(size: 10.5, color: _N.outline),
                              ),
                            ),
                          if (_hasText(rows[i]['note']))
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                rows[i]['note'].toString(),
                                style: _sans(
                                  size: 11,
                                  color: _N.outline,
                                  height: 1.4,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard(Map<String, dynamic> data) {
    final rows = <MapEntry<String, String>>[
      if (_hasText(data['type_label']))
        MapEntry('Resolution', data['type_label'].toString()),
      if (_hasText(data['reason_label']))
        MapEntry('Reason', data['reason_label'].toString()),
      if (data['quantity'] != null)
        MapEntry('Quantity', data['quantity'].toString()),
      if (_hasText(data['refund_method']))
        MapEntry('Refund to', _refundMethodLabel(data)),
      if (_hasText(data['store_name']))
        MapEntry('Store', data['store_name'].toString()),
      if (_hasText(data['created_at']))
        MapEntry('Requested', data['created_at'].toString()),
    ];

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Request details',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(row.key,
                        style: _sans(size: 11.5, color: _N.outline)),
                  ),
                  Expanded(
                    child: Text(row.value,
                        style:
                            _sans(size: 12, weight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          if (_hasText(data['details'])) ...[
            const Divider(height: 18, color: Color(0xFFE8E4E2)),
            Text(
              data['details'].toString(),
              style:
                  _sans(size: 12, color: _N.onSurface, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }

  String _refundMethodLabel(Map<String, dynamic> data) {
    final method = data['refund_method'].toString();
    if (method == 'bank') return 'Bank account';
    if (method == 'ewallet') return 'E-wallet';
    return 'Original payment method';
  }

  Widget _buildNoteCard({
    required String title,
    required String body,
    required Color color,
  }) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: _sans(size: 12.5, weight: FontWeight.w700, color: color)),
          const SizedBox(height: 6),
          Text(body,
              style: _sans(size: 12, color: _N.onSurface, height: 1.5)),
        ],
      ),
    );
  }

  Widget _buildTrackingCard(Map<String, dynamic> data) {
    final tracking = Map<String, dynamic>.from(data['tracking'] as Map);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Return parcel',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            '${tracking['courier'] ?? ''} · ${tracking['tracking_number'] ?? ''}',
            style: _sans(size: 12.5, weight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions() {
    final actions = _actions;
    final widgets = <Widget>[];

    Widget button(String label, IconData icon, VoidCallback onTap,
        {bool filled = false, bool destructive = false}) {
      final color = destructive ? _N.danger : _N.primary;
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: filled
            ? FilledButton.icon(
                onPressed: _busy ? null : onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  disabledBackgroundColor: _N.outlineVariant,
                  shape: const StadiumBorder(),
                ),
                icon: Icon(icon, size: 18),
                label: Text(label,
                    style: _sans(
                      size: 13,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    )),
              )
            : OutlinedButton.icon(
                onPressed: _busy ? null : onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: color,
                  side: BorderSide(color: color),
                  shape: const StadiumBorder(),
                ),
                icon: Icon(icon, size: 18),
                label: Text(label,
                    style: _sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: color,
                    )),
              ),
      );
    }

    if (actions['can_add_tracking'] == true) {
      widgets.add(button('Add Return Tracking', Icons.local_shipping_outlined,
          _addTracking, filled: true));
      widgets.add(const SizedBox(height: 10));
    }
    if (actions['can_confirm_refund'] == true) {
      widgets.add(button('Confirm Refund Received',
          Icons.check_circle_outline, _confirmRefund, filled: true));
      widgets.add(const SizedBox(height: 10));
    }
    if (actions['can_accept_rejection'] == true) {
      widgets.add(button("Accept Seller's Decision",
          Icons.task_alt_outlined, _acceptRejection));
      widgets.add(const SizedBox(height: 10));
    }
    if (actions['can_escalate'] == true) {
      widgets.add(button('Escalate to Support', Icons.support_agent_outlined,
          _escalate));
      widgets.add(const SizedBox(height: 10));
    }
    if (actions['can_cancel'] == true) {
      widgets.add(button('Cancel Return Request', Icons.close,
          _cancel, destructive: true));
    }

    return widgets;
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'refunded':
      case 'completed':
        return _N.success;
      case 'rejected':
      case 'cancelled':
        return _N.danger;
      case 'refund_pending':
        return _N.amber;
      default:
        return _N.secondary;
    }
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x4DC1C8C2)),
      ),
      child: child,
    );
  }
}
