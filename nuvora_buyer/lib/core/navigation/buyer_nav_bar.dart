// ============================================================
// buyer_nav_bar.dart
// The ONE bottom navigation bar for every buyer screen.
//
// The look is copied from the rider app's floating bar (separate
// copy, the rider files are never imported or edited):
//   • floating rounded bar (radius 36) with a soft green shadow
//   • frosted white background and a thin green border
//   • one green pill sliding behind the active icon
//   • 23 px icons, 48 px touch targets, no text labels
//
// [BuyerTabShell] keeps the four tab screens alive in an
// IndexedStack, so switching tabs never reloads data, flashes a
// blank page or resets scroll. The pill slides and the icon
// scales; both animations are skipped when the phone asks for
// reduced motion.
//
// Destinations live only here, in [buyerNavItems] and
// [buyerTabScreen]. Screens only render
// `BuyerNavBar(current: BuyerTab.x)`.
//
// Counts come from the existing buyer summary
// (GET /api/buyer/summary). Switching tabs never touches the
// stored token, so the login session survives.
// ============================================================

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../api/buyer_api.dart';
import '../data/buyer_guest_cart.dart';
import '../widgets/buyer_top_actions.dart';
import '../../dashboard/mockup_screens/home_screen.dart';
import '../../dashboard/mockup_screens/wishlist_screen.dart';
import '../../dashboard/mockup_screens/notifications_screen.dart';
import '../../dashboard/mockup_screens/profile_screen.dart';
import '../../dashboard/mockup_screens/product_details_screen.dart';
import '../../dashboard/mockup_screens/seller_store_screen.dart';
import '../../dashboard/mockup_screens/messages_screen.dart';
import '../../dashboard/mockup_screens/chat_thread_screen.dart';
import '../../dashboard/mockup_screens/cart_screen.dart';
import '../../dashboard/mockup_screens/checkout_screen.dart';

// ── Design tokens (copied from the rider bar) ───────────────
class _NavColors {
  static const bar = Color(0xD2FFFFFF); // white @ 82%
  static const border = Color(0x3316A34A); // green @ 20%
  static const shadow = Color(0x1F064E3B);
  static const pill = Color(0xFF0F7A38); // rider primaryDark
  static const iconMuted = Color(0xFF6B7C72); // rider muted
  static const badge = Color(0xFFDC2626); // rider danger
}

/// The buyer app's top-level destinations.
enum BuyerTab { home, wishlist, notifications, account }

// ── Detail-page navigation ───────────────────────────────────
//
// Every product and store link in the app goes through these helpers,
// so a product or store opens the same page from Home, Search, a
// wishlist card, a notification or another store's grid.

Route<void> buyerProductRoute(int productId, {BuyerTab? from}) =>
    MaterialPageRoute<void>(
      builder: (_) => MockupProductDetailsScreen(
        productId: productId,
        fromTab: from,
      ),
    );

Route<void> buyerStoreRoute(int sellerId, {BuyerTab? from}) =>
    MaterialPageRoute<void>(
      builder: (_) => MockupSellerStoreScreen(
        sellerId: sellerId,
        fromTab: from,
      ),
    );

Route<void> buyerMessagesRoute() => MaterialPageRoute<void>(
      builder: (_) => const MockupMessagesScreen(),
    );

/// One buyer ↔ store thread — the same `conversations` row the inbox
/// lists, the website's /messages shows and the seller answers in
/// Seller Centre → Messages.
Route<void> buyerChatRoute({
  required int conversationId,
  required int sellerId,
  required String storeName,
  int? attachProductId,
}) =>
    MaterialPageRoute<void>(
      builder: (_) => BuyerChatScreen(
        conversationId: conversationId,
        sellerId: sellerId,
        storeName: storeName,
        attachProductId: attachProductId,
      ),
    );

Route<void> buyerCartRoute() => MaterialPageRoute<void>(
      builder: (_) => const MockupCartScreen(),
    );

/// Checkout opened straight from a product's Buy Now, with the one line the
/// backend priced — no cart row is involved.
Route<void> buyerCheckoutRoute({
  required List<Map<String, dynamic>> items,
  String? voucherCode,
  double voucherDiscount = 0,
}) =>
    MaterialPageRoute<void>(
      builder: (_) => MockupCheckoutScreen(
        items: items,
        voucherCode: voucherCode,
        voucherDiscount: voucherDiscount,
      ),
    );

/// Opens a product by its database id (the id the website uses in
/// `/products/{id}`), so a shared link opens the same item in both apps.
void openBuyerProduct(
  BuildContext context,
  int productId, {
  BuyerTab? from,
}) {
  if (productId <= 0) return;
  Navigator.of(context).push(buyerProductRoute(productId, from: from));
}

/// Opens a store by its seller id (the website's `/stores/{id}`).
void openBuyerStore(BuildContext context, int sellerId, {BuyerTab? from}) {
  if (sellerId <= 0) return;
  Navigator.of(context).push(buyerStoreRoute(sellerId, from: from));
}

/// The id of a product card from the catalogue endpoints.
int buyerProductIdOf(Map<String, dynamic>? product) {
  final raw = product?['id'];
  if (raw is num) return raw.toInt();
  return int.tryParse('${raw ?? ''}') ?? 0;
}

/// The seller id carried by a catalogue card (`store.id`).
int buyerStoreIdOf(Map<String, dynamic>? product) {
  final store = product?['store'];
  if (store is! Map) return 0;
  final raw = store['id'];
  if (raw is num) return raw.toInt();
  return int.tryParse('${raw ?? ''}') ?? 0;
}

/// One shared page frame for every detail page (product, store, cart,
/// messages): the top bar with Cart · Messages · Notifications and the
/// floating bottom bar both live in this file, so no screen repeats
/// navigation code.
class BuyerPageScaffold extends StatelessWidget {
  const BuyerPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.current,
    this.bottom,
    this.actions,
    this.onBack,
  });

  /// Centered top-bar title (normally the store name).
  final String title;

  /// Optional small line under the title.
  final String? subtitle;

  final Widget body;

  /// Highlighted bottom-navigation tab, when the page belongs to one.
  final BuyerTab? current;

  /// Optional fixed bar above the bottom navigation (product CTA bar).
  final Widget? bottom;

  /// Extra top-bar actions shown before Cart · Messages · Notifications.
  final List<Widget>? actions;

  final VoidCallback? onBack;

  static const Color surface = Color(0xFFFCF9F8);
  static const Color forest = Color(0xFF173628);
  static const Color muted = Color(0xFF424844);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: forest,
        leading: BackButton(onPressed: onBack),
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
                color: muted,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: Color(0xFF727973)),
              ),
          ],
        ),
        actions: [
          ...?actions,
          const BuyerTopActions(),
          const SizedBox(width: 4),
        ],
      ),
      body: body,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (bottom != null) bottom!,
          BuyerNavBar(current: current),
        ],
      ),
    );
  }
}

class BuyerNavItem {
  const BuyerNavItem({
    required this.tab,
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final BuyerTab tab;
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Every bottom-navigation item, in order. Edit this list (and
/// [buyerTabScreen]) to add or change a destination.
const List<BuyerNavItem> buyerNavItems = <BuyerNavItem>[
  BuyerNavItem(
    tab: BuyerTab.home,
    label: 'Home',
    icon: Icons.storefront_outlined,
    activeIcon: Icons.storefront,
  ),
  BuyerNavItem(
    tab: BuyerTab.wishlist,
    label: 'Wishlist',
    icon: Icons.favorite_border_rounded,
    activeIcon: Icons.favorite_rounded,
  ),
  BuyerNavItem(
    tab: BuyerTab.notifications,
    label: 'Notifications',
    icon: Icons.notifications_none_rounded,
    activeIcon: Icons.notifications_rounded,
  ),
  BuyerNavItem(
    tab: BuyerTab.account,
    label: 'Account',
    icon: Icons.person_outline_rounded,
    activeIcon: Icons.person_rounded,
  ),
];

/// The one place that maps a tab to its screen.
Widget buyerTabScreen(BuyerTab tab, {bool showNavBar = true}) {
  switch (tab) {
    case BuyerTab.home:
      return MockupHomeScreen(showNavBar: showNavBar);
    case BuyerTab.wishlist:
      return MockupWishlistScreen(showNavBar: showNavBar);
    case BuyerTab.notifications:
      return MockupNotificationsScreen(showNavBar: showNavBar);
    case BuyerTab.account:
      return MockupProfileScreen(showNavBar: showNavBar);
  }
}

/// Gives nested screens a way to switch tabs without pushing a new
/// screen (and without losing the other tabs' scroll positions).
class BuyerTabScope extends InheritedWidget {
  const BuyerTabScope({
    super.key,
    required this.current,
    required this.select,
    required super.child,
  });

  final BuyerTab current;
  final ValueChanged<BuyerTab> select;

  @override
  bool updateShouldNotify(BuyerTabScope oldWidget) =>
      oldWidget.current != current;

  static BuyerTabScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BuyerTabScope>();
}

/// A tab switch requested by a page that is pushed above [BuyerTabShell]
/// (a product, store, cart or messages page).
///
/// Those pages cannot see [BuyerTabScope] because they are built by the
/// Navigator, above the shell, so they ask the live shell instead. The
/// shell switches its IndexedStack, which keeps every tab's data and
/// scroll alive.
class BuyerTabs {
  BuyerTabs._();

  /// Set by a detail page, applied and cleared by the shell.
  static final ValueNotifier<BuyerTab?> requested =
      ValueNotifier<BuyerTab?>(null);

  static void request(BuyerTab tab) => requested.value = tab;
}

/// Opens a tab and keeps the signed-in session.
///
/// Inside [BuyerTabShell] this switches the existing screen (state
/// and scroll stay alive). Any screens pushed on top are popped
/// first, so the buyer always lands on the tab they tapped.
void openBuyerTab(BuildContext context, BuyerTab tab) {
  final scope = BuyerTabScope.maybeOf(context);
  final navigator = Navigator.of(context);

  if (scope != null) {
    navigator.popUntil((route) => route.isFirst);
    scope.select(tab);
    return;
  }

  // Detail pages sit above the shell. Pop back to it and ask it to switch,
  // instead of pushing a brand-new shell that would re-download every tab.
  navigator.popUntil((route) => route.isFirst);
  BuyerTabs.request(tab);
}

/// The four main screens, kept alive together behind one bar.
class BuyerTabShell extends StatefulWidget {
  const BuyerTabShell({super.key, this.initialTab = BuyerTab.home});

  final BuyerTab initialTab;

  @override
  State<BuyerTabShell> createState() => _BuyerTabShellState();
}

class _BuyerTabShellState extends State<BuyerTabShell>
    with SingleTickerProviderStateMixin {
  late BuyerTab _current;
  late final List<Widget> _screens;
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    _current = widget.initialTab;
    _screens = [
      for (final item in buyerNavItems) buyerTabScreen(item.tab, showNavBar: false),
    ];
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1,
    );
    BuyerTabs.requested.addListener(_applyRequestedTab);
    WidgetsBinding.instance.addPostFrameCallback((_) => BuyerNavCounts.refresh());
  }

  @override
  void dispose() {
    BuyerTabs.requested.removeListener(_applyRequestedTab);
    _fade.dispose();
    super.dispose();
  }

  /// Switches to the tab a detail page asked for, then clears the request
  /// so the same tab can be asked for again later.
  void _applyRequestedTab() {
    final tab = BuyerTabs.requested.value;
    if (tab == null) return;

    BuyerTabs.requested.value = null;
    if (!mounted) return;
    _select(tab);
  }

  void _select(BuyerTab tab) {
    if (tab == _current) return;

    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    setState(() => _current = tab);
    if (reduceMotion) {
      _fade.value = 1;
    } else {
      _fade.forward(from: 0);
    }
    BuyerNavCounts.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final index = buyerNavItems.indexWhere((item) => item.tab == _current);
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final fade = Tween<double>(begin: 0.86, end: 1).animate(
      CurvedAnimation(parent: _fade, curve: Curves.easeOut),
    );

    return BuyerTabScope(
      current: _current,
      select: _select,
      child: Scaffold(
        backgroundColor: const Color(0xFFFCF9F8),
        body: FadeTransition(
          opacity: reduceMotion ? const AlwaysStoppedAnimation(1) : fade,
          // IndexedStack lays out every tab once and only paints the
          // selected one, so data, form state and scroll survive.
          child: IndexedStack(
            index: index < 0 ? 0 : index,
            children: _screens,
          ),
        ),
        bottomNavigationBar: BuyerNavBar(current: _current),
      ),
    );
  }
}

/// Cart, message and notification counts, read from the existing
/// buyer data. One shared notifier means every screen's top bar and
/// bottom bar show the same numbers without fetching again.
class BuyerNavCounts {
  BuyerNavCounts._();

  static final ValueNotifier<int> cart = ValueNotifier<int>(0);
  static final ValueNotifier<int> notifications = ValueNotifier<int>(0);

  /// The buyer messages API does not exist yet, so there is no
  /// unread count to read. Kept as a notifier so the badge appears
  /// automatically when that data becomes available.
  static final ValueNotifier<int> messages = ValueNotifier<int>(0);

  static Future<void> refresh() async {
    try {
      if (!await BuyerApi.instance.hasSession()) {
        // Signed out: the badge reflects the device guest cart, which is
        // merged into the account cart on sign-in.
        cart.value = await BuyerGuestCart.count();
        messages.value = 0;
        notifications.value = 0;
        return;
      }

      final data = await BuyerApi.instance.summary();
      cart.value = (data['cart_count'] as num?)?.toInt() ?? 0;
      messages.value = 0;
      notifications.value =
          (data['notification_count'] as num?)?.toInt() ?? 0;
    } catch (_) {
      // Signed out or offline: the bars simply show no badges.
      cart.value = 0;
      messages.value = 0;
      notifications.value = 0;
    }
  }
}

/// Frosted, floating bottom navigation bar shared by every buyer screen.
class BuyerNavBar extends StatefulWidget {
  const BuyerNavBar({
    super.key,
    this.current,
  });

  /// The tab this screen belongs to, used for the active pill.
  /// Null on detail screens that are not a tab (product, store, ...).
  final BuyerTab? current;

  @override
  State<BuyerNavBar> createState() => _BuyerNavBarState();
}

class _BuyerNavBarState extends State<BuyerNavBar> {
  static const double _pillWidth = 48;
  static const double _pillHeight = 30;
  static const double _vPad = 9;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => BuyerNavCounts.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final index = buyerNavItems.indexWhere((item) => item.tab == widget.current);
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final slideDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 260);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            boxShadow: const [
              BoxShadow(
                color: _NavColors.shadow,
                blurRadius: 22,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(36),
            // Frosted glass: the page behind the bar is blurred.
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: _NavColors.bar,
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(color: _NavColors.border),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final cell = constraints.maxWidth / buyerNavItems.length;
                    final left =
                        cell * index + (cell - _pillWidth) / 2;

                    return SizedBox(
                      height: _pillHeight + _vPad * 2,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (index >= 0)
                            AnimatedPositioned(
                              duration: slideDuration,
                              curve: Curves.easeOutCubic,
                              left: left,
                              top: _vPad,
                              width: _pillWidth,
                              height: _pillHeight,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _NavColors.pill,
                                  borderRadius:
                                      BorderRadius.circular(_pillHeight / 2),
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              for (var i = 0; i < buyerNavItems.length; i++)
                                _buildItem(
                                  buyerNavItems[i],
                                  i == index,
                                  reduceMotion: reduceMotion,
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItem(
    BuyerNavItem item,
    bool active, {
    required bool reduceMotion,
  }) {
    Widget icon = Icon(
      active ? item.activeIcon : item.icon,
      size: 23,
      color: active ? Colors.white : _NavColors.iconMuted,
    );

    if (item.tab == BuyerTab.notifications) {
      icon = ValueListenableBuilder<int>(
        valueListenable: BuyerNavCounts.notifications,
        builder: (_, count, child) => _Badged(icon: child!, count: count),
        child: icon,
      );
    }

    return Expanded(
      child: Semantics(
        container: true,
        button: true,
        selected: active,
        label: item.label,
        child: Tooltip(
          message: item.label,
          child: InkWell(
            onTap: () {
              if (active) {
                // Already this tab: a product/store page on top of it just
                // returns to the tab, instead of ignoring the tap.
                Navigator.of(context).popUntil((route) => route.isFirst);
                return;
              }
              openBuyerTab(context, item.tab);
            },
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: _pillHeight + _vPad * 2,
              child: Center(
                child: AnimatedScale(
                  scale: active ? 1.09 : 1,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badged extends StatelessWidget {
  const _Badged({required this.icon, required this.count});

  final Widget icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return icon;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          top: -5,
          right: -11,
          child: Container(
            constraints: const BoxConstraints(minWidth: 16),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: _NavColors.badge,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: Colors.white, width: 1.4),
            ),
            child: Text(
              count > 99 ? '99+' : '$count',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                height: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
