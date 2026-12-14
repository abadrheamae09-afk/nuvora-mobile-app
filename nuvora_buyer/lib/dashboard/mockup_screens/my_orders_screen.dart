// ============================================================
// my_orders_screen.dart
// The buyer's real orders, grouped into the app's five tabs.
//
// Data comes from GET /api/buyer/orders, which reads the same
// `orders` / `order_items` rows the website's /orders page reads
// for the signed-in buyer. Tab counts are the server's counts, so
// they always match the list underneath them.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';
import '../../core/widgets/buyer_top_actions.dart';
import 'mockup_theme.dart';
import 'mockup_widgets.dart';
import 'order_details_screen.dart';
import 'write_review_screen.dart';

// ── Design tokens (from the redesign) ───────────────────────
class _N {
  static const primary = Color(0xFF173628); // deep forest pine
  static const primaryDeep = Color(0xFF012114);
  static const secondary = Color(0xFF44664B);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const surfaceContainer = Color(0xFFF0EDED);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);

  static const hairline = Color(0x0D173628); // rgba(23,54,40,.05)
  static const shadow = Color(0x0A173628); // rgba(23,54,40,.04)

  // Register these families in pubspec.yaml (or swap for google_fonts).
  // If they are not registered, Flutter falls back to the default font.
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

String _money(num value) {
  final hasCents = value % 1 != 0;
  final parts = value.toStringAsFixed(hasCents ? 2 : 0).split('.');
  final digits = parts.first;
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '₱$buffer${parts.length > 1 ? '.${parts.last}' : ''}';
}

// The "To Pay" tab is intentionally not shown. Pending-payment orders are
// still listed with the "To Ship" tab so no order ever disappears. "All" is
// the first tab (selected by default) and "Reviewed" the last; it lists the
// buyer's real reviews from GET /api/buyer/reviews.
const List<String> _tabKeys = [
  'all',
  'to_ship',
  'to_receive',
  'completed',
  'cancelled',
];

const List<String> _tabLabels = [
  'All',
  'To Ship',
  'To Receive',
  'Completed',
  'Cancelled',
  'Reviewed',
];

const int _reviewedTab = 5;

class MockupMyOrdersScreen extends StatefulWidget {
  const MockupMyOrdersScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<MockupMyOrdersScreen> createState() => _MockupMyOrdersScreenState();
}

class _MockupMyOrdersScreenState extends State<MockupMyOrdersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  List<Map<String, dynamic>> _orders = const [];
  Map<String, dynamic> _counts = const {};
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _reviews = const [];
  bool _reviewsLoading = true;
  String? _reviewsError;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: _tabLabels.length,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, _tabLabels.length - 1),
    );
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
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
      final data = await BuyerApi.instance.orders();
      final rows = data['orders'];
      if (!mounted) return;

      setState(() {
        _orders = [
          for (final row in (rows is List ? rows : const []))
            if (row is Map) Map<String, dynamic>.from(row),
        ];
        _counts = data['counts'] is Map
            ? Map<String, dynamic>.from(data['counts'] as Map)
            : const {};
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
        _error = 'Could not load your orders. Check your connection.';
      });
    }

    _loadReviews();
  }

  Future<void> _loadReviews() async {
    if (mounted) {
      setState(() {
        _reviewsLoading = true;
        _reviewsError = null;
      });
    }

    try {
      final data = await BuyerApi.instance.myReviews();
      final rows = data['reviews'];
      if (!mounted) return;
      setState(() {
        _reviews = [
          for (final row in (rows is List ? rows : const []))
            if (row is Map) Map<String, dynamic>.from(row),
        ];
        _reviewsLoading = false;
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _reviewsLoading = false;
        _reviewsError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reviewsLoading = false;
        _reviewsError =
            'Could not load your reviews. Check your connection.';
      });
    }
  }

  List<Map<String, dynamic>> _ordersForTab(int tab) => [
        for (final order in _orders)
          if (_matchesTab(order, tab)) order,
      ];

  /// "All" lists every order the server returned, so nothing disappears
  /// from the buyer even when its status has no tab of its own.
  /// Pending-payment orders stay visible in "To Ship".
  bool _matchesTab(Map<String, dynamic> order, int tab) {
    if (tab == 0) return true;
    final key = order['tab']?.toString();
    if (key == _tabKeys[tab]) return true;
    return tab == 1 && key == 'to_pay';
  }

  int _countForTab(int tab) {
    if (tab == _reviewedTab) return _reviews.length;
    if (tab == 0) {
      final all = (_counts['all'] as num?)?.toInt();
      return all ?? _orders.length;
    }
    final value = _counts[_tabKeys[tab]];
    var count = (value as num?)?.toInt() ?? _ordersForTab(tab).length;
    if (tab == 1) {
      final pending = (_counts['to_pay'] as num?)?.toInt() ?? 0;
      count += pending;
    }
    return count;
  }

  Color _statusColor(String tab) {
    switch (tab) {
      case 'to_receive':
        return MColors.primaryLight;
      case 'completed':
        return MColors.success;
      case 'cancelled':
        return MColors.danger;
      case 'to_ship':
        return MColors.info;
      default:
        return MColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: const BuyerNavBar(current: BuyerTab.account),
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _N.primary,
        titleSpacing: 0,
        title: Text('My Orders', style: _serif(size: 18, height: 1.3)),
        actions: const [
          BuyerTopActions(iconColor: _N.primary),
          SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0x40C1C8C2)),
              ),
            ),
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              labelPadding: const EdgeInsets.symmetric(horizontal: 12),
              labelColor: _N.primary,
              unselectedLabelColor: _N.onSurfaceVariant,
              indicator: const UnderlineTabIndicator(
                borderSide: BorderSide(width: 2.5, color: _N.primary),
              ),
              indicatorSize: TabBarIndicatorSize.label,
              labelStyle: _sans(size: 13, weight: FontWeight.w700),
              unselectedLabelStyle:
                  _sans(size: 13, weight: FontWeight.w500),
              tabs: List.generate(_tabLabels.length, _buildTab),
            ),
          ),
        ),
      ),
      body: _buildBody(),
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
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.cloud_off_rounded, size: 40, color: _N.secondary),
          const SizedBox(height: 12),
          Text('Orders could not load',
              textAlign: TextAlign.center, style: _serif(size: 18)),
          const SizedBox(height: 6),
          Text(_error!,
              textAlign: TextAlign.center,
              style: _sans(size: 12, color: _N.outline)),
          const SizedBox(height: 14),
          Center(
            child: OutlinedButton(
              onPressed: _load,
              child: const Text('Try again'),
            ),
          ),
        ],
      );
    }

    return TabBarView(
      controller: _tabCtrl,
      children: List.generate(
        _tabLabels.length,
        (i) => i == _reviewedTab ? _buildReviewedTab() : _buildOrderTab(i),
      ),
    );
  }

  // ── Reviewed tab (real reviews from GET /api/buyer/reviews) ──
  Widget _buildReviewedTab() {
    if (_reviewsLoading) {
      return const Center(
        child: CircularProgressIndicator(color: _N.primary),
      );
    }

    if (_reviewsError != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.cloud_off_rounded, size: 40, color: _N.secondary),
          const SizedBox(height: 12),
          Text('Reviews could not load',
              textAlign: TextAlign.center, style: _serif(size: 18)),
          const SizedBox(height: 6),
          Text(_reviewsError!,
              textAlign: TextAlign.center,
              style: _sans(size: 12, color: _N.outline)),
          const SizedBox(height: 14),
          Center(
            child: OutlinedButton(
              onPressed: _loadReviews,
              child: const Text('Try again'),
            ),
          ),
        ],
      );
    }

    if (_reviews.isEmpty) {
      return const MEmptyState(
        icon: Icons.rate_review_outlined,
        title: "You haven't reviewed any products yet.",
        subtitle: 'Reviews you write on delivered orders will appear here.',
      );
    }

    return RefreshIndicator(
      color: _N.primary,
      onRefresh: _loadReviews,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _reviews.length,
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (_, i) => _buildReviewCard(_reviews[i]),
      ),
    );
  }

  Widget _buildReviewCard(Map<String, dynamic> review) {
    final reviewId = (review['id'] as num?)?.toInt() ?? 0;
    final orderId = (review['order_id'] as num?)?.toInt() ?? 0;
    final orderNumber = (review['order_number'] ?? '').toString();
    final productName =
        (review['product_name'] ?? 'Product').toString();
    final rating = (review['rating'] as num?)?.toInt() ?? 0;
    final date = (review['date'] ?? '').toString();
    final canEdit = review['can_edit'] == true;

    void openOrder() => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MockupOrderDetailsScreen(
              orderId: orderId,
              orderNumber: orderNumber,
            ),
          ),
        );

    void editReview() {
      final item = <String, dynamic>{
        'id': (review['order_item_id'] as num?)?.toInt() ?? 0,
        'name': productName,
        'image': review['product_image'],
        'store_name': review['store_name'],
        'review': <String, dynamic>{
          'id': reviewId,
          'rating': rating,
          'body': (review['body'] ?? '').toString(),
        },
      };

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BuyerWriteReviewScreen(
            orderId: orderId,
            orderNumber: orderNumber,
            item: item,
          ),
        ),
      ).then((saved) {
        if (saved == true) _loadReviews();
      });
    }

    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: BuyerProductImage(
                    url: review['product_image'],
                    label: productName,
                    iconSize: 26,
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
                    Text(
                      productName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(
                          size: 14,
                          weight: FontWeight.w700,
                          color: _N.primary,
                          height: 1.3),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        ...List.generate(
                          5,
                          (i) => Icon(
                            i < rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 15,
                            color: i < rating
                                ? const Color(0xFFFABC4D)
                                : _N.outlineVariant,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          date,
                          style: _sans(size: 11, color: _N.outline),
                        ),
                      ],
                    ),
                    if (orderNumber.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Order #$orderNumber',
                        style: _sans(size: 12, color: _N.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if ((review['body'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              review['body'].toString().trim(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: _sans(
                  size: 12, color: _N.onSurfaceVariant, height: 1.45),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: openOrder,
                style: TextButton.styleFrom(
                  foregroundColor: _N.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('View order'),
              ),
              const Spacer(),
              if (canEdit)
                _pillButton(
                  label: 'Edit Review',
                  outlined: true,
                  onPressed: editReview,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // Tab label with the count the server reports for that tab.
  Widget _buildTab(int i) {
    final count = _countForTab(i);
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_tabLabels[i]),
          if (count > 0) ...[
            const SizedBox(width: 6),
            Container(
              width: 16,
              height: 16,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: _N.primary,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$count',
                style: _sans(
                  size: 10,
                  weight: FontWeight.w700,
                  color: Colors.white,
                  height: 1,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderTab(int tab) {
    final orders = _ordersForTab(tab);
    if (orders.isEmpty) {
      return MEmptyState(
        icon: Icons.inbox_outlined,
        title: tab == 0 ? 'No orders yet' : 'No orders here',
        subtitle: tab == 0
            ? 'Your orders will appear here after checkout.'
            : tab == 1
                ? 'You have no orders to ship.'
                : tab == 3
                    ? 'No completed orders yet.'
                    : 'Nothing in this category yet.',
      );
    }

    return RefreshIndicator(
      color: _N.primary,
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: orders.length,
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (_, i) => _buildOrderCard(orders[i], tab),
      ),
    );
  }

  // ── Order card ──────────────────────────────────────────
  Widget _buildOrderCard(Map<String, dynamic> order, int tab) {
    final orderNumber = (order['order_number'] ?? '').toString();
    final orderId = (order['id'] as num?)?.toInt() ?? 0;
    final seller = (order['seller_name'] ?? 'NUVORA Store').toString();
    final items = order['items'] is List ? order['items'] as List : const [];
    final first = items.isNotEmpty && items.first is Map
        ? Map<String, dynamic>.from(items.first as Map)
        : <String, dynamic>{};
    final itemCount = (order['item_count'] as num?)?.toInt() ?? items.length;
    final total = (order['total'] as num?)?.toDouble() ?? 0;
    final tabKey = order['tab']?.toString() ?? '';
    final statusLabel = (order['status_label'] ??
            (_tabKeys.indexOf(tabKey) >= 0
                ? _tabLabels[_tabKeys.indexOf(tabKey)]
                : 'Order'))
        .toString();
    final statusColor = _statusColor(tabKey);
    final payment =
        (order['payment_method'] ?? '').toString().trim();

    Future<void> openDetails() async {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MockupOrderDetailsScreen(
            orderId: orderId,
            orderNumber: orderNumber,
          ),
        ),
      );
      // The buyer may have cancelled the order on the details screen, so the
      // tab counts and this card's status are reloaded on the way back.
      if (mounted) await _load();
    }

    return GestureDetector(
      onTap: openDetails,
      child: Container(
        padding: const EdgeInsets.all(16),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Merchant bar + status pill
            Row(
              children: [
                const Icon(Icons.storefront_outlined,
                    size: 16, color: _N.secondary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    seller.toUpperCase(),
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
                const SizedBox(width: 4),
                const Icon(Icons.verified, size: 15, color: _N.secondary),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: Color.lerp(Colors.white, statusColor, 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    statusLabel,
                    style: _sans(
                      size: 11,
                      weight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: _N.surfaceContainer),
            const SizedBox(height: 12),

            // Order meta
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Order #$orderNumber',
                    style: _sans(
                      size: 12,
                      weight: FontWeight.w500,
                      color: _N.onSurfaceVariant,
                    ),
                  ),
                ),
                Icon(
                  tabKey == 'to_ship'
                      ? Icons.hourglass_empty_rounded
                      : Icons.account_balance_wallet_outlined,
                  size: 14,
                  color: _N.outline,
                ),
                const SizedBox(width: 4),
                Text(
                  payment.isEmpty
                      ? (tabKey == 'to_ship'
                          ? 'Awaiting payment'
                          : 'Payment received')
                      : payment,
                  style: _sans(size: 12, color: _N.outline),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Product block
            Row(
              children: [
                Container(
                  width: 72,
                  height: 88,
                  decoration: BoxDecoration(
                    color: _N.sageWash,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: BuyerProductImage(
                    url: first['image']?.toString(),
                    label: first['name']?.toString(),
                    iconSize: 28,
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
                        '$itemCount ${itemCount == 1 ? 'item' : 'items'}',
                        style: _sans(
                            size: 14, weight: FontWeight.w500, height: 1.3),
                      ),
                      if ((first['name'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          first['name'].toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _sans(size: 12, color: _N.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text('from $seller',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _sans(size: 12, color: _N.outline)),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('Total',
                              style: _sans(size: 12, color: _N.outline)),
                          const Spacer(),
                          Text(
                            _money(total),
                            style: _sans(
                              size: 17,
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

            // Status note
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xB3F6F3F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x33C1C8C2)),
              ),
              child: Row(
                children: [
                  Icon(_noteIcon(tabKey), size: 18, color: _N.secondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _noteText(tabKey),
                      style: _sans(
                          size: 12,
                          color: _N.onSurfaceVariant,
                          height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Actions
            if (tabKey == 'completed')
              Row(
                children: [
                  Expanded(
                    child: _pillButton(
                      label: 'Rate & Review',
                      outlined: true,
                      onPressed: openDetails,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _pillButton(
                      label: 'Buy Again',
                      outlined: false,
                      onPressed: openDetails,
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _pillButton(
                      label: 'Contact Seller',
                      icon: Icons.chat_bubble_outline,
                      outlined: true,
                      onPressed: () {},
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _pillButton(
                      label: 'Order Details',
                      outlined: false,
                      onPressed: openDetails,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _pillButton({
    required String label,
    required bool outlined,
    required VoidCallback onPressed,
    IconData? icon,
  }) {
    final textColor = outlined ? _N.primary : Colors.white;
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: textColor),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _sans(size: 12, weight: FontWeight.w600, color: textColor),
          ),
        ),
      ],
    );

    final padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 11);
    return outlined
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: _N.primary,
              side: const BorderSide(color: _N.primary),
              padding: padding,
              shape: const StadiumBorder(),
            ),
            child: child,
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: _N.primary,
              foregroundColor: Colors.white,
              padding: padding,
              shape: const StadiumBorder(),
            ),
            child: child,
          );
  }

  IconData _noteIcon(String tabKey) {
    switch (tabKey) {
      case 'to_ship':
        return Icons.inventory_2_outlined;
      case 'to_receive':
        return Icons.local_shipping_outlined;
      case 'completed':
        return Icons.check_circle_outline;
      case 'cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.schedule;
    }
  }

  String _noteText(String tabKey) {
    switch (tabKey) {
      case 'to_ship':
        return 'The seller is preparing your order for shipment.';
      case 'to_receive':
        return 'Your parcel is on its way to you.';
      case 'completed':
        return 'Delivered. Tell others what you think of it!';
      case 'cancelled':
        return 'This order was cancelled.';
      default:
        return 'We are updating this order.';
    }
  }
}
