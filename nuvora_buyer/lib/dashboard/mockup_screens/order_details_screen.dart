// ============================================================
// order_details_screen.dart
// One real order from GET /api/buyer/orders/{id}.
//
// Every product container has its own "Order timeline" dropdown,
// built from the same order status history the buyer website shows.
// Delivered / completed orders also show "Write a Review" (or
// "Edit Review" once reviewed) and "Return / Refund" (or
// "View Return Status") for that product only.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';
import 'buyer_cancel_order_sheet.dart';
import 'return_request_screen.dart';
import 'return_status_screen.dart';
import 'write_review_screen.dart';

class _N {
  static const primary = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const secondaryFixed = Color(0xFFC5ECCA);
  static const secondaryContainer = Color(0xFFC2E9C7);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const surfaceContainer = Color(0xFFF0EDED);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const amber = Color(0xFFFABC4D);
  static const success = Color(0xFF2F855A);
  static const danger = Color(0xFFB3261E);

  static const hairline = Color(0x0D173628);
  static const shadow = Color(0x0A173628);
  static const divider = Color(0x33C1C8C2);

  static const serifFamily = 'PlayfairDisplay';
  static const sansFamily = 'PlusJakartaSans';
}

TextStyle _serif({
  double size = 18,
  FontWeight weight = FontWeight.w600,
  Color color = _N.primary,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: _N.serifFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

TextStyle _sans({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _N.onSurface,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: _N.sansFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

/// `₱1,250.00` — every amount is shown with two decimals.
String _money(num value) {
  final parts = value.toStringAsFixed(2).split('.');
  final digits = parts.first;
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '₱$buffer.${parts.last}';
}

class MockupOrderDetailsScreen extends StatefulWidget {
  const MockupOrderDetailsScreen({
    super.key,
    required this.orderId,
    this.orderNumber,
  });

  final int orderId;
  final String? orderNumber;

  @override
  State<MockupOrderDetailsScreen> createState() =>
      _MockupOrderDetailsScreenState();
}

class _MockupOrderDetailsScreenState extends State<MockupOrderDetailsScreen> {
  Map<String, dynamic>? _order;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _timeline = const [];
  Map<String, dynamic>? _timelineOrder;

  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  /// Which product containers have their timeline open. Kept across the
  /// automatic refresh so polling never closes a dropdown the buyer opened.
  final Set<int> _expanded = <int>{};

  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final data = await BuyerApi.instance.orderDetail(widget.orderId);
      if (!mounted) return;

      setState(() {
        _apply(data);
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
        _error = 'Could not load this order. Check your connection.';
      });
    }
  }

  /// Silent refresh while the screen is open. Never shows a loader and never
  /// touches [_expanded], so the timeline that is open stays open.
  Future<void> _refresh() async {
    if (_refreshing || _loading) return;
    _refreshing = true;

    try {
      final data = await BuyerApi.instance.orderDetail(widget.orderId);
      if (!mounted) return;
      setState(() => _apply(data));
    } catch (_) {
      // Keep the last good data; the next poll tries again.
    } finally {
      _refreshing = false;
    }
  }

  void _apply(Map<String, dynamic> data) {
    final order = data['order'];
    _order = order is Map ? Map<String, dynamic>.from(order) : null;

    final items = data['items'];
    _items = [
      for (final item in (items is List ? items : const []))
        if (item is Map) Map<String, dynamic>.from(item),
    ];

    final timeline = data['timeline'];
    _timeline = [
      for (final step in (timeline is List ? timeline : const []))
        if (step is Map) Map<String, dynamic>.from(step),
    ];

    final timelineOrder = data['timeline_order'];
    _timelineOrder = timelineOrder is Map
        ? Map<String, dynamic>.from(timelineOrder)
        : null;
  }

  bool get _isDelivered {
    final status = _order?['status']?.toString();
    return status == 'completed' || status == 'delivered';
  }

  @override
  Widget build(BuildContext context) {
    final orderNumber =
        _order?['order_number']?.toString() ?? widget.orderNumber ?? '';

    return Scaffold(
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _N.primary,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Order Details', style: _serif(size: 18, height: 1.2)),
            Text(
              orderNumber.isEmpty ? 'Loading…' : '#$orderNumber',
              style: _sans(
                size: 11,
                weight: FontWeight.w500,
                color: _N.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh order',
            onPressed: _refreshing ? null : _refresh,
            icon: const Icon(Icons.refresh, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: const BuyerNavBar(current: BuyerTab.account),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _N.primary),
      );
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          const Icon(Icons.cloud_off_rounded, size: 42, color: _N.secondary),
          const SizedBox(height: 12),
          Text('Order could not load',
              textAlign: TextAlign.center, style: _serif(size: 18)),
          const SizedBox(height: 6),
          Text(_error!,
              textAlign: TextAlign.center,
              style: _sans(size: 12, color: _N.outline)),
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ),
        ],
      );
    }

    final order = _order;
    if (order == null) {
      return const SizedBox.shrink();
    }

    return RefreshIndicator(
      color: _N.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _buildStatusBanner(order),
          _buildCancelSection(order),
          const SizedBox(height: 14),
          _buildAddressCard(order),
          const SizedBox(height: 14),
          for (final item in _items) ...[
            _buildItemContainer(item),
            const SizedBox(height: 14),
          ],
          _buildPaymentCard(order),
          const SizedBox(height: 14),
          _buildInfoCard(order),
        ],
      ),
    );
  }

  // ── Status hero ─────────────────────────────────────────
  Widget _buildStatusBanner(Map<String, dynamic> order) {
    final status = order['status']?.toString() ?? '';
    final isCancelled = status == 'cancelled';
    final isRefunded = status == 'refunded';

    final accent = isCancelled
        ? _N.danger
        : isRefunded
            ? _N.amber
            : _N.secondaryFixed;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: _N.primary,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0x66012114),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0x1AFFFFFF)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isCancelled
                        ? Icons.cancel_outlined
                        : isRefunded
                            ? Icons.assignment_return_outlined
                            : Icons.local_shipping_outlined,
                    size: 15,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isCancelled
                        ? 'ORDER CANCELLED'
                        : isRefunded
                            ? 'ORDER REFUNDED'
                            : 'NUVORA EXPRESS',
                    style: _sans(
                      size: 10,
                      weight: FontWeight.w700,
                      color: accent,
                      letterSpacing: 0.9,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              order['status_label']?.toString() ?? 'Order',
              style: _serif(
                size: 24,
                color: Colors.white,
                height: 1.3,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.schedule, size: 16, color: _N.amber),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Placed ${order['created_at'] ?? ''}',
                    style: _sans(
                      size: 13,
                      color: const Color(0xF2ACCEBA),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x26FFFFFF))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${order['item_count'] ?? 0} ${(order['item_count'] ?? 0) == 1 ? 'item' : 'items'} • ${order['payment_label'] ?? ''}',
                      style: _sans(
                        size: 12,
                        color: const Color(0xB3ACCEBA),
                      ),
                    ),
                  ),
                  Text(
                    _money((order['total'] as num?)?.toDouble() ?? 0),
                    style: _sans(
                      size: 16,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Cancel order ────────────────────────────────────────
  ///
  /// Shown while the order can still be cancelled. Once it ships the button
  /// disappears (the backend rejects cancellation too), and a cancelled order
  /// shows the reason the buyer submitted.
  Widget _buildCancelSection(Map<String, dynamic> order) {
    final status = order['status']?.toString() ?? '';
    final cancellation = order['cancellation'] is Map
        ? Map<String, dynamic>.from(order['cancellation'] as Map)
        : null;

    if (status == 'cancelled') {
      final note = (cancellation?['note'] ?? 'Cancelled by buyer').toString();
      final at = (cancellation?['at'] ?? '').toString();

      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4F3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF3C6C2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFFDDFDC),
                    ),
                    child: const Icon(Icons.cancel_outlined,
                        size: 17, color: _N.danger),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Order cancelled',
                      style: _sans(
                        size: 14,
                        weight: FontWeight.w700,
                        color: _N.danger,
                      ),
                    ),
                  ),
                  if (at.isNotEmpty)
                    Text(
                      at,
                      style: _sans(size: 10, color: _N.danger),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                note,
                style: _sans(
                  size: 12,
                  height: 1.5,
                  color: const Color(0xFF7F1D1D),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (order['can_cancel'] == true) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: _N.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _N.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Need to cancel this order?',
                style: _sans(
                  size: 13,
                  weight: FontWeight.w700,
                  color: _N.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'You can cancel until the store hands the parcel to the courier.',
                style: _sans(
                  size: 11,
                  height: 1.45,
                  color: _N.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () => _openCancel(order),
                  icon: const Icon(Icons.cancel_outlined, size: 17),
                  label: Text(
                    'Cancel order',
                    style: _sans(
                      size: 13,
                      weight: FontWeight.w700,
                      color: _N.danger,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _N.danger,
                    side: const BorderSide(color: Color(0xFFE3B4AF)),
                    backgroundColor: const Color(0xFFFFF7F6),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (status == 'shipped') {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          children: [
            const Icon(Icons.lock_outline, size: 14, color: _N.outline),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'This order has shipped and can no longer be cancelled.',
                style: _sans(size: 11, color: _N.outline),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Future<void> _openCancel(Map<String, dynamic> order) async {
    final cancelled = await showBuyerCancelOrderSheet(
      context,
      orderId: widget.orderId,
      orderNumber: order['order_number']?.toString(),
      storeName: _items.isNotEmpty
          ? _items.first['store_name']?.toString()
          : null,
    );

    if (cancelled != true || !mounted) return;

    await _load();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Order cancelled. The store has been notified.'),
        backgroundColor: _N.success,
      ),
    );
  }

  // ── Delivery address ────────────────────────────────────
  Widget _buildAddressCard(Map<String, dynamic> order) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(Icons.location_on_outlined, 'Delivery Address'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  order['full_name']?.toString() ?? '',
                  style: _sans(
                    size: 14,
                    weight: FontWeight.w600,
                    color: _N.primary,
                  ),
                ),
              ),
              Text(
                order['mobile']?.toString() ?? '',
                style: _sans(size: 12, color: _N.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            order['address']?.toString() ?? '',
            style: _sans(size: 13, color: _N.onSurfaceVariant, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ── Product container ───────────────────────────────────
  Widget _buildItemContainer(Map<String, dynamic> item) {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    final expanded = _expanded.contains(id);
    final variant = [item['color'], item['size']]
        .map((value) => (value ?? '').toString().trim())
        .where((value) => value.isNotEmpty)
        .join(' · ');

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined,
                  size: 16, color: _N.secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item['store_name']?.toString().toUpperCase() ?? 'STORE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _sans(
                    size: 11,
                    weight: FontWeight.w700,
                    color: _N.primary,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const Icon(Icons.verified, size: 15, color: _N.secondary),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _N.sageWash,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _N.hairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: BuyerProductImage(
                  url: item['image'],
                  label: item['name']?.toString(),
                  iconSize: 26,
                  backgroundColor: _N.sageWash,
                  placeholderColor: _N.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['name']?.toString() ?? 'Product',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(
                        size: 14,
                        weight: FontWeight.w500,
                        color: _N.primary,
                        height: 1.3,
                      ),
                    ),
                    if (variant.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(variant,
                          style: _sans(size: 11, color: _N.outline)),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text('Qty: ${item['qty'] ?? 1}',
                            style: _sans(
                                size: 12, color: _N.onSurfaceVariant)),
                        const Spacer(),
                        Text(
                          _money((item['line_total'] as num?)?.toDouble() ??
                              (item['price'] as num?)?.toDouble() ??
                              0),
                          style: _sans(
                            size: 16,
                            weight: FontWeight.w700,
                            color: _N.primary,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _N.divider),
          // ── Timeline dropdown ─────────────────────────
          Semantics(
            button: true,
            expanded: expanded,
            label: 'Order timeline for ${item['name']}',
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() {
                if (expanded) {
                  _expanded.remove(id);
                } else {
                  _expanded.add(id);
                }
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.timeline, size: 18, color: _N.secondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Order timeline',
                        style: _sans(
                          size: 13,
                          weight: FontWeight.w700,
                          color: _N.primary,
                        ),
                      ),
                    ),
                    Text(
                      expanded ? 'Hide' : 'Show',
                      style: _sans(size: 11, color: _N.outline),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: const Icon(Icons.keyboard_arrow_down,
                          size: 20, color: _N.primary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _buildTimeline(),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (_isDelivered) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: _N.divider),
            const SizedBox(height: 12),
            _buildItemActions(item),
          ],
        ],
      ),
    );
  }

  // ── Timeline ────────────────────────────────────────────
  Widget _buildTimeline() {
    final steps = _visibleSteps();

    if (steps.isEmpty) {
      return Text(
        'No timeline is available for this order yet.',
        style: _sans(size: 12, color: _N.outline),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          _timelineStep(steps[i], last: i == steps.length - 1),
      ],
    );
  }

  List<Map<String, dynamic>> _visibleSteps() {
    final status = _order?['status']?.toString();
    final cancelled = status == 'cancelled';
    final refunded = status == 'refunded';

    final steps = <Map<String, dynamic>>[];

    for (final step in _timeline) {
      final done = step['is_done'] == true;
      final current = step['is_current'] == true;

      if ((cancelled || refunded) && !done) continue;

      steps.add({
        'label': step['label'],
        'timestamp': step['timestamp'],
        'done': done,
        'current': current,
        'tone': 'normal',
      });
    }

    if (cancelled) {
      steps.add({
        'label': 'Cancelled',
        'timestamp': _timelineOrder?['cancelled_at'],
        'done': true,
        'current': true,
        'tone': 'danger',
      });
    }

    if (refunded) {
      steps.add({
        'label': 'Refunded',
        'timestamp': _order?['refunded_at'],
        'done': true,
        'current': true,
        'tone': 'amber',
      });
    }

    return steps;
  }

  Widget _timelineStep(Map<String, dynamic> step, {required bool last}) {
    final done = step['done'] == true;
    final current = step['current'] == true;
    final tone = step['tone']?.toString() ?? 'normal';

    final color = tone == 'danger'
        ? _N.danger
        : tone == 'amber'
            ? _N.amber
            : done
                ? _N.primary
                : _N.outlineVariant;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                Container(
                  width: current ? 18 : 12,
                  height: current ? 18 : 12,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? color : Colors.white,
                    border: Border.all(
                      color: color,
                      width: current ? 3 : 1.5,
                    ),
                  ),
                  child: current
                      ? const Icon(Icons.check, size: 9, color: Colors.white)
                      : null,
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done
                          ? _N.secondaryContainer
                          : _N.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 4 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step['label']?.toString() ?? '',
                    style: _sans(
                      size: 13,
                      weight: current ? FontWeight.w700 : FontWeight.w500,
                      color: done ? color : _N.outline,
                    ),
                  ),
                  if ((step['timestamp'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      step['timestamp'].toString(),
                      style: _sans(size: 11, color: _N.onSurfaceVariant),
                    ),
                  ] else if (!done) ...[
                    const SizedBox(height: 1),
                    Text(
                      'Next expected step',
                      style: _sans(size: 11, color: _N.outline),
                    ),
                  ],
                  if (current)
                    Text(
                      'Current step',
                      style: _sans(
                        size: 10,
                        weight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Review / return actions ─────────────────────────────
  Widget _buildItemActions(Map<String, dynamic> item) {
    final review = item['review'] is Map
        ? Map<String, dynamic>.from(item['review'] as Map)
        : null;
    final returnRequest = item['return_request'] is Map
        ? Map<String, dynamic>.from(item['return_request'] as Map)
        : null;

    final canReview = item['can_review'] == true;
    final canEditReview = item['can_edit_review'] == true;
    final canReturn = item['can_return'] == true;
    final returnReason = item['return_disabled_reason']?.toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (review != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _N.sageWash,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle,
                          size: 13, color: _N.success),
                      const SizedBox(width: 4),
                      Text('Reviewed',
                          style: _sans(
                            size: 11,
                            weight: FontWeight.w700,
                            color: _N.success,
                          )),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                for (var i = 0; i < 5; i++)
                  Icon(
                    i < ((review['rating'] as num?)?.toInt() ?? 0)
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 15,
                    color: _N.amber,
                  ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 340;
            final reviewButton = _actionButton(
              label: review == null ? 'Write a Review' : 'Edit Review',
              icon: review == null
                  ? Icons.rate_review_outlined
                  : Icons.edit_outlined,
              filled: false,
              enabled: review == null ? canReview : canEditReview,
              onPressed: () => _openReview(item),
            );
            final returnButton = _actionButton(
              label: returnRequest != null
                  ? 'View Return Status'
                  : 'Return / Refund',
              icon: returnRequest != null
                  ? Icons.fact_check_outlined
                  : Icons.assignment_return_outlined,
              filled: false,
              enabled: returnRequest != null || canReturn,
              onPressed: () => _openReturn(item, returnRequest),
            );

            if (stacked) {
              return Column(
                children: [
                  SizedBox(width: double.infinity, child: reviewButton),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: returnButton),
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: reviewButton),
                const SizedBox(width: 10),
                Expanded(child: returnButton),
              ],
            );
          },
        ),
        if (review == null &&
            !canReview &&
            (item['review_reason'] ?? '').toString().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(item['review_reason'].toString(),
                style: _sans(size: 11, color: _N.outline)),
          ),
        if (returnRequest == null &&
            !canReturn &&
            (returnReason ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(returnReason!,
                style: _sans(size: 11, color: _N.danger)),
          ),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required bool filled,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon,
            size: 17,
            color: filled
                ? Colors.white
                : enabled
                    ? _N.primary
                    : _N.outline),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _sans(
              size: 12,
              weight: FontWeight.w600,
              color: filled
                  ? Colors.white
                  : enabled
                      ? _N.primary
                      : _N.outline,
            ),
          ),
        ),
      ],
    );

    const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 12);
    return SizedBox(
      height: 48,
      child: filled
          ? FilledButton(
              onPressed: enabled ? onPressed : null,
              style: FilledButton.styleFrom(
                backgroundColor: _N.primary,
                disabledBackgroundColor: _N.surfaceContainer,
                padding: padding,
                shape: const StadiumBorder(),
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: enabled ? onPressed : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: _N.primary,
                side: BorderSide(
                    color: enabled ? _N.primary : _N.outlineVariant),
                padding: padding,
                shape: const StadiumBorder(),
              ),
              child: child,
            ),
    );
  }

  Future<void> _openReview(Map<String, dynamic> item) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BuyerWriteReviewScreen(
          orderId: widget.orderId,
          orderNumber: _order?['order_number']?.toString(),
          item: item,
        ),
      ),
    );

    if (changed == true && mounted) await _refresh();
  }

  Future<void> _openReturn(
    Map<String, dynamic> item,
    Map<String, dynamic>? existing,
  ) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => existing != null
            ? BuyerReturnStatusScreen(
                returnId: (existing['id'] as num?)?.toInt() ?? 0,
              )
            : BuyerReturnRequestScreen(
                orderId: widget.orderId,
                itemId: (item['id'] as num?)?.toInt() ?? 0,
              ),
      ),
    );

    if (changed == true && mounted) await _refresh();
  }

  // ── Payment summary ─────────────────────────────────────
  Widget _buildPaymentCard(Map<String, dynamic> order) {
    final discount = (order['discount'] as num?)?.toDouble() ?? 0;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            null,
            'Payment Summary',
            trailing: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0x4DC2E9C7),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _N.secondaryContainer),
              ),
              child: Text(
                order['payment_label']?.toString() ?? 'Cash on Delivery',
                style: _sans(
                  size: 11,
                  weight: FontWeight.w600,
                  color: _N.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _row('Merchandise',
              _money((order['subtotal'] as num?)?.toDouble() ?? 0)),
          const SizedBox(height: 8),
          _row('Shipping Fee',
              _money((order['shipping_fee'] as num?)?.toDouble() ?? 0)),
          if (discount > 0) ...[
            const SizedBox(height: 8),
            _row(
              'Voucher${(order['voucher_code'] ?? '').toString().isNotEmpty ? ' (${order['voucher_code']})' : ''}',
              '−${_money(discount)}',
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _N.divider)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text('Total to pay on delivery',
                      style: _serif(size: 16, weight: FontWeight.w700)),
                ),
                Text(
                  _money((order['total'] as num?)?.toDouble() ?? 0),
                  style:
                      _serif(size: 22, weight: FontWeight.w700, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Order information ───────────────────────────────────
  Widget _buildInfoCard(Map<String, dynamic> order) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(Icons.receipt_long_outlined, 'Order Information'),
          const SizedBox(height: 14),
          _row('Order ID', '#${order['order_number'] ?? ''}', semibold: true),
          if ((order['waybill_number'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            _row('Waybill', order['waybill_number'].toString()),
          ],
          const SizedBox(height: 10),
          _row('Order Date', order['created_at']?.toString() ?? ''),
          if ((order['courier'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            _row('Courier', order['courier'].toString()),
          ],
        ],
      ),
    );
  }

  // ── Shared pieces ───────────────────────────────────────
  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _N.hairline),
        boxShadow: const [
          BoxShadow(
            color: _N.shadow,
            blurRadius: 16,
            spreadRadius: -2,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionHeader(IconData? icon, String title, {Widget? trailing}) {
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _N.divider)),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(
                color: Color(0x99C2E9C7),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 16, color: _N.primary),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(title, style: _serif(size: 17, height: 1.3))),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool semibold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: _sans(size: 13, color: _N.onSurfaceVariant)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: _sans(
              size: 13,
              weight: semibold ? FontWeight.w700 : FontWeight.w500,
              color: _N.primary,
            ),
          ),
        ),
      ],
    );
  }
}
