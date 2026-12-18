// ============================================================
// notifications_screen.dart
// The buyer's notifications, read from the same `notifications` rows
// the website's bell page lists (GET /api/buyer/notifications).
//
// Nothing here is local: the read state, the counts and the hidden
// rows all come from the backend, so marking a notification as read
// on the phone shows as read on the website too (and the other way
// around, after a refresh or when the app resumes).
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_top_actions.dart';
import 'messages_screen.dart';
import 'mockup_widgets.dart';
import 'my_orders_screen.dart';

class _T {
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const containerLow = Color(0xFFF6F3F2);
  static const container = Color(0xFFF0EDED);
  static const containerHigh = Color(0xFFEAE7E7);

  static const primary = Color(0xFF012114);
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);

  static const primaryContainer = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const secondaryContainer = Color(0xFFC2E9C7);
  static const onSecondaryContainer = Color(0xFF486A4F);
  static const tertiary = Color(0xFF281900);
  static const tertiaryFixed = Color(0xFFFFDEAD);
  static const tertiaryFixedDim = Color(0xFFFABC4D);
  static const onTertiaryContainer = Color(0xFFC68E21);
  static const shadow = Color(0x0A173628); // ~4% pine
  static const hairline = Color(0x0F173628); // ~6% pine

  static const headlineFont = 'Playfair Display';
  static const bodyFont = 'Plus Jakarta Sans';
}

TextStyle _headline(double size,
        {FontWeight w = FontWeight.w600, Color color = _T.primary}) =>
    TextStyle(
      fontFamily: _T.headlineFont,
      fontSize: size,
      fontWeight: w,
      color: color,
      height: 1.2,
      letterSpacing: -0.2,
    );

TextStyle _body(double size,
        {FontWeight w = FontWeight.w400,
        Color color = _T.onSurfaceVariant,
        double? height,
        double letterSpacing = 0}) =>
    TextStyle(
      fontFamily: _T.bodyFont,
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

/// The tabs the website's notifications page exposes. Mobile uses the same
/// names so both list the same rows for the same tab.
class _NotifTab {
  const _NotifTab(this.id, this.label);

  final String id;
  final String label;
}

const List<_NotifTab> _tabs = [
  _NotifTab('all', 'All'),
  _NotifTab('unread', 'Unread'),
  _NotifTab('orders', 'Orders'),
  _NotifTab('parcels', 'Parcels'),
  _NotifTab('vouchers', 'Vouchers'),
  _NotifTab('wishlist', 'Wishlist'),
  _NotifTab('messages', 'Messages'),
  _NotifTab('announcements', 'Announcements'),
];

enum _Section { today, yesterday, earlier }

/// One `notifications` row, shaped by the backend's own formatter.
class _Notif {
  _Notif({
    required this.id,
    required this.title,
    required this.body,
    required this.time,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.category,
    required this.section,
    required this.createdAt,
    required this.url,
    required this.type,
    required this.isRead,
  });

  final String id;
  final String title;
  final String body;
  final String time;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String category;
  final _Section section;
  final DateTime? createdAt;
  final String url;
  final String type;

  bool isRead;

  /// A notification the buyer can open. The backend's `url` is the website
  /// path; [_destination] maps it onto the matching mobile screen.
  bool get isOpenable => url.isNotEmpty && url != '#';

  String get actionLabel {
    switch (category) {
      case 'orders':
        return 'View order';
      case 'parcels':
        return 'Track parcel';
      case 'wishlist':
        return 'View item';
      case 'vouchers':
        return 'View vouchers';
      case 'messages':
        return 'Open chat';
      default:
        return 'View';
    }
  }

  /// Builds a row from the backend payload. Unknown fields fall back to
  /// neutral values so one odd row never breaks the list.
  static _Notif fromJson(Map<String, dynamic> json) {
    final category = (json['category'] ?? 'orders').toString();
    final style = _styleFor(category);
    final created = DateTime.tryParse((json['created_ts'] ?? '').toString())
        ?.toLocal();

    return _Notif(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['message'] ?? '').toString(),
      time: (json['created_at'] ?? '').toString(),
      icon: style.icon,
      iconColor: style.color,
      iconBg: style.background,
      category: category,
      section: _sectionFor(created),
      createdAt: created,
      url: (json['url'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      isRead: json['is_unread'] != true,
    );
  }
}

class _NotifStyle {
  const _NotifStyle(this.icon, this.color, this.background);

  final IconData icon;
  final Color color;
  final Color background;
}

_NotifStyle _styleFor(String category) {
  switch (category) {
    case 'parcels':
      return const _NotifStyle(
          Icons.local_shipping_outlined, _T.primaryContainer, _T.secondaryContainer);
    case 'vouchers':
      return const _NotifStyle(
          Icons.local_offer_outlined, _T.tertiary, _T.tertiaryFixed);
    case 'wishlist':
      return const _NotifStyle(
          Icons.favorite_border_rounded, Color(0xFFBA1A1A), Color(0xFFFFDAD6));
    case 'messages':
      return const _NotifStyle(
          Icons.chat_bubble_outline_rounded, _T.secondary, _T.containerHigh);
    case 'announcements':
      return const _NotifStyle(
          Icons.campaign_outlined, _T.onTertiaryContainer, _T.tertiaryFixed);
    case 'orders':
      return const _NotifStyle(
          Icons.inventory_2_outlined, _T.secondary, _T.secondaryContainer);
    default:
      return const _NotifStyle(
          Icons.notifications_none_rounded, _T.primary, _T.containerHigh);
  }
}

_Section _sectionFor(DateTime? created) {
  if (created == null) return _Section.earlier;

  final now = DateTime.now();
  final day = DateTime(created.year, created.month, created.day);
  final today = DateTime(now.year, now.month, now.day);
  final difference = today.difference(day).inDays;

  if (difference <= 0) return _Section.today;
  if (difference == 1) return _Section.yesterday;
  return _Section.earlier;
}

class MockupNotificationsScreen extends StatefulWidget {
  const MockupNotificationsScreen({super.key, this.showNavBar = true});

  /// False when hosted by [BuyerTabShell].
  final bool showNavBar;

  @override
  State<MockupNotificationsScreen> createState() =>
      _MockupNotificationsScreenState();
}

class _MockupNotificationsScreenState extends State<MockupNotificationsScreen>
    with WidgetsBindingObserver {
  String _tab = 'all';
  int _page = 1;
  int _lastPage = 1;

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  List<_Notif> _items = <_Notif>[];
  Map<String, int> _counts = const {};

  /// Notification ids with a request in flight, so a double tap never sends
  /// two writes for the same row.
  final Set<String> _busy = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the website (or from the background) re-reads the
    // rows the backend holds, so read state can't go stale.
    if (state == AppLifecycleState.resumed && !_loading) {
      unawaited(_load(silent: true));
    }
  }

  int get _unreadCount => _counts['unread'] ?? 0;

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      if (!await BuyerApi.instance.hasSession()) {
        if (!mounted) return;
        setState(() {
          _items = <_Notif>[];
          _counts = const {};
          _loading = false;
          _error = null;
          _page = 1;
          _lastPage = 1;
        });
        return;
      }

      final data = await BuyerApi.instance.notifications(tab: _tab, page: 1);
      final rows = data['notifications'];
      final items = <_Notif>[
        for (final row in (rows is List ? rows : const []))
          if (row is Map) _Notif.fromJson(Map<String, dynamic>.from(row)),
      ];

      final counts = <String, int>{};
      final rawCounts = data['counts'];
      if (rawCounts is Map) {
        rawCounts.forEach((key, value) {
          if (value is num) counts[key.toString()] = value.toInt();
        });
      }

      if (!mounted) return;
      setState(() {
        _items = items;
        _counts = counts;
        _page = 1;
        _lastPage = (data['last_page'] as num?)?.toInt() ?? 1;
        _loading = false;
        _error = null;
      });

      unawaited(BuyerNavCounts.refresh());
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.statusCode == 401
            ? 'Please sign in to see your notifications.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load your notifications. Check your connection.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _lastPage) return;

    setState(() => _loadingMore = true);

    try {
      final data = await BuyerApi.instance
          .notifications(tab: _tab, page: _page + 1);
      final rows = data['notifications'];
      final next = <_Notif>[
        for (final row in (rows is List ? rows : const []))
          if (row is Map) _Notif.fromJson(Map<String, dynamic>.from(row)),
      ];

      if (!mounted) return;
      setState(() {
        _page += 1;
        _lastPage = (data['last_page'] as num?)?.toInt() ?? _lastPage;
        _items = [..._items, ...next];
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _toast('Could not load more notifications. Try again.');
    }
  }

  void _selectTab(String tab) {
    if (_tab == tab) return;
    setState(() {
      _tab = tab;
      _items = <_Notif>[];
    });
    unawaited(_load());
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _markAllRead() async {
    if (_unreadCount <= 0) return;

    final previous = [for (final item in _items) item.isRead];

    setState(() {
      for (final item in _items) {
        item.isRead = true;
      }
      _counts = {..._counts, 'unread': 0};
    });

    try {
      await BuyerApi.instance.markAllNotificationsRead();
      unawaited(BuyerNavCounts.refresh());
      unawaited(_load(silent: true));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _items.length && i < previous.length; i++) {
          _items[i].isRead = previous[i];
        }
      });
      _toast('Could not mark your notifications as read. Try again.');
    }
  }

  Future<void> _markRead(_Notif notif) async {
    if (notif.isRead || _busy.contains(notif.id)) return;

    setState(() {
      notif.isRead = true;
      _counts = {
        ..._counts,
        'unread': ((_counts['unread'] ?? 1) - 1).clamp(0, 999),
      };
    });
    _busy.add(notif.id);

    try {
      await BuyerApi.instance.markNotificationRead(notif.id);
      unawaited(BuyerNavCounts.refresh());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        notif.isRead = false;
        _counts = {
          ..._counts,
          'unread': (_counts['unread'] ?? 0) + 1,
        };
      });
      _toast('Could not mark this notification as read. Try again.');
    } finally {
      _busy.remove(notif.id);
    }
  }

  Future<void> _hide(_Notif notif) async {
    final index = _items.indexOf(notif);
    if (index < 0) return;

    setState(() {
      _items = [..._items]..removeAt(index);
      if (!notif.isRead) {
        _counts = {
          ..._counts,
          'unread': ((_counts['unread'] ?? 1) - 1).clamp(0, 999),
        };
      }
    });

    try {
      await BuyerApi.instance.hideNotification(notif.id);
      unawaited(BuyerNavCounts.refresh());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _items = [..._items]..insert(index, notif);
      });
      _toast('Could not delete this notification. Try again.');
    }
  }

  /// Opens the screen behind a notification and marks it as read first, the
  /// same order the website's page uses.
  Future<void> _open(_Notif notif) async {
    unawaited(_markRead(notif));

    final uri = Uri.tryParse(notif.url);
    final path = uri?.path ?? '';

    if (path.contains('/products/') || path.startsWith('/product/')) {
      final id = uri?.pathSegments.isEmpty == false
          ? int.tryParse(uri!.pathSegments.last)
          : null;
      if (id != null && mounted) {
        openBuyerProduct(context, id, from: BuyerTab.notifications);
      }
      return;
    }

    if (path.contains('/orders')) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MockupMyOrdersScreen()),
      );
      return;
    }

    if (path.contains('wishlist')) {
      openBuyerTab(context, BuyerTab.wishlist);
      return;
    }

    if (path.contains('messages') || notif.category == 'messages') {
      await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const MockupMessagesScreen()));
      return;
    }

    if (path.contains('voucher')) {
      openBuyerTab(context, BuyerTab.account);
      return;
    }

    // Announcements and anything else without a mobile destination stay put.
  }

  // ----------------------------------------------------------
  // BUILD
  // ----------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: widget.showNavBar
          ? const BuyerNavBar(current: BuyerTab.notifications)
          : null,
      backgroundColor: _T.surface,
      appBar: AppBar(
        backgroundColor: _T.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: _T.primaryContainer,
        title: Text(
          'NUVORA',
          style: _headline(20).copyWith(letterSpacing: 2.2),
        ),
        actions: const [
          BuyerTopActions(iconColor: _T.primaryContainer),
          SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(92),
          child: Container(
            decoration: const BoxDecoration(
              color: _T.surface,
              boxShadow: [
                BoxShadow(
                  color: _T.shadow,
                  blurRadius: 16,
                  spreadRadius: -2,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildTitleRow(),
                _buildFilterChips(),
              ],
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
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: _T.primaryContainer),
              SizedBox(height: 14),
              Text('Loading notifications…', style: TextStyle(
                fontFamily: _T.bodyFont,
                fontSize: 12,
                color: _T.outline,
              )),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return _MState(
        icon: Icons.wifi_off_rounded,
        title: 'Could not load notifications',
        subtitle: _error!,
        actionLabel: 'Try again',
        onAction: () => _load(),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        color: _T.primaryContainer,
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 80, 24, kBuyerNavBottomPadding),
          children: [
            _MState(
              icon: Icons.notifications_none_rounded,
              title: 'No notifications yet',
              subtitle: _tab == 'all'
                  ? 'Order updates, vouchers and announcements will appear here.'
                  : 'Nothing in this tab yet.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: _T.primaryContainer,
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, kBuyerNavBottomPadding),
        children: [
          ..._buildSections(_items),
          if (_page < _lastPage) ...[
            const SizedBox(height: 18),
            Center(
              child: TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                style: TextButton.styleFrom(
                  backgroundColor: _T.containerLow,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999)),
                ),
                child: _loadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _T.primaryContainer,
                        ),
                      )
                    : Text('Load older notifications',
                        style: _body(12,
                            w: FontWeight.w600,
                            color: _T.primaryContainer)),
              ),
            ),
          ],
          const SizedBox(height: 20),
          _buildArchiveHint(),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // APP BAR PIECES
  // ----------------------------------------------------------
  Widget _buildTitleRow() {
    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Row(
          children: [
            Text('Notifications', style: _headline(24)),
            const SizedBox(width: 10),
            if (_unreadCount > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _T.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$_unreadCount Unread',
                  style: _body(11,
                      w: FontWeight.w700,
                      color: _T.onSecondaryContainer,
                      letterSpacing: 0.2),
                ),
              ),
            const Spacer(),
            _buildTuneMenu(),
          ],
        ),
      ),
    );
  }

  // The website offers "mark all read"; deleting happens per notification.
  Widget _buildTuneMenu() {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      color: _T.card,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (value) {
        if (value == 'read') unawaited(_markAllRead());
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'read',
          enabled: _unreadCount > 0,
          child: Row(
            children: [
              const Icon(Icons.done_all_rounded,
                  size: 18, color: _T.primaryContainer),
              const SizedBox(width: 10),
              Text('Mark all read',
                  style: _body(14,
                      w: FontWeight.w600, color: _T.primaryContainer)),
            ],
          ),
        ),
      ],
      child: Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(
          color: _T.containerLow,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.tune_rounded,
            size: 19, color: _T.onSurfaceVariant),
      ),
    );
  }

  Widget _buildFilterChips() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
        children: [
          for (final tab in _tabs) _chip(tab),
        ],
      ),
    );
  }

  Widget _chip(_NotifTab tab) {
    final selected = _tab == tab.id;
    final count = _counts[tab.id] ?? 0;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => _selectTab(tab.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? _T.primaryContainer : _T.containerLow,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tab.label,
                style: _body(
                  12,
                  w: FontWeight.w600,
                  letterSpacing: 0.2,
                  color: selected ? Colors.white : _T.onSurfaceVariant,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? const Color(0x33FFFFFF) : _T.container,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: _body(10,
                        w: FontWeight.w700,
                        color: selected ? Colors.white : _T.onSurfaceVariant),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // SECTIONS
  // ----------------------------------------------------------
  List<Widget> _buildSections(List<_Notif> items) {
    const titles = {
      _Section.today: 'Today',
      _Section.yesterday: 'Yesterday',
      _Section.earlier: 'Earlier',
    };

    final widgets = <Widget>[];
    for (final section in _Section.values) {
      final group = items.where((n) => n.section == section).toList();
      if (group.isEmpty) continue;

      final unread = group.where((n) => !n.isRead).length;

      widgets.add(Padding(
        padding: EdgeInsets.only(
            top: widgets.isEmpty ? 0 : 22, bottom: 12, left: 2, right: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              titles[section]!.toUpperCase(),
              style: _body(11,
                  w: FontWeight.w700,
                  color: _T.outline,
                  letterSpacing: 1.2),
            ),
            Text(
              unread > 0
                  ? '$unread new'
                  : '${group.length} ${group.length == 1 ? 'update' : 'updates'}',
              style: _body(11,
                  w: FontWeight.w600,
                  color: unread > 0 ? _T.secondary : _T.outline),
            ),
          ],
        ),
      ));

      for (var i = 0; i < group.length; i++) {
        widgets.add(_buildTile(group[i]));
        if (i != group.length - 1) widgets.add(const SizedBox(height: 12));
      }
    }
    return widgets;
  }

  // ----------------------------------------------------------
  // TILE
  // ----------------------------------------------------------
  Widget _buildTile(_Notif n) {
    return Dismissible(
      key: ValueKey('notif_${n.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: const Color(0xFFFFDAD6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline_rounded,
            color: Color(0xFFBA1A1A)),
      ),
      onDismissed: (_) => unawaited(_hide(n)),
      child: GestureDetector(
        onTap: () => unawaited(_open(n)),
        child: Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _T.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _T.hairline),
            boxShadow: const [
              BoxShadow(
                color: _T.shadow,
                blurRadius: 16,
                spreadRadius: -2,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Unread accent ribbon (left edge)
              if (!n.isRead)
                const Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 4,
                  child: ColoredBox(color: _T.primaryContainer),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(n.isRead ? 14 : 18, 14, 14, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Icon badge
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: n.iconBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(n.icon, color: n.iconColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    // Content
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        n.title,
                                        style: _body(
                                          14,
                                          w: n.isRead
                                              ? FontWeight.w600
                                              : FontWeight.w700,
                                          color: n.isRead
                                              ? _T.onSurface
                                              : _T.primaryContainer,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                    if (!n.isRead) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: _T.secondary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  n.time,
                                  style: _body(11,
                                      w: FontWeight.w500,
                                      color: _T.outline),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            n.body,
                            style: _body(12, height: 1.55),
                          ),
                          if (n.isOpenable) ...[
                            const SizedBox(height: 10),
                            _buildActionRow(n),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionRow(_Notif n) {
    final filled = !n.isRead;

    return Row(
      children: [
        const Spacer(),
        Container(
          padding: EdgeInsets.fromLTRB(12, 6, filled ? 8 : 12, 6),
          decoration: BoxDecoration(
            color: filled ? _T.primaryContainer : _T.container,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                n.actionLabel,
                style: _body(
                  11,
                  w: FontWeight.w600,
                  color: filled ? Colors.white : _T.primaryContainer,
                ),
              ),
              if (filled) ...[
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right_rounded,
                    size: 14, color: Colors.white),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // FOOTER HINT
  // ----------------------------------------------------------
  Widget _buildArchiveHint() {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: _T.containerLow,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline_rounded,
                size: 15, color: _T.outline),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Notifications stay in sync with your Nuvora account.',
                style: _body(11, color: _T.outline, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact empty / error block used by the notification list.
class _MState extends StatelessWidget {
  const _MState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: _T.containerLow,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: _T.outline),
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: _body(15,
                  w: FontWeight.w700, color: _T.onSurface, height: 1.35)),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: _body(12, color: _T.outline, height: 1.5)),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                backgroundColor: _T.primaryContainer,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999)),
              ),
              child: Text(actionLabel!,
                  style: _body(12, w: FontWeight.w600, color: Colors.white)),
            ),
          ],
        ],
      ),
    );
  }
}
