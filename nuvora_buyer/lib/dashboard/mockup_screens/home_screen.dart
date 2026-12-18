// ============================================================
// home_screen.dart
// Buyer home screen — "Botanical Boutique" design.
//
// DESIGN-ONLY: loading, caching, refresh, wishlist, add-to-cart,
// personalisation and navigation are exactly the same as before.
// Only the visuals changed (see lib/widgets/home/ for the pieces).
//
// Data is REAL: Featured + newest products come from the same
// public endpoints the buyer website uses
// (/api/landing/featured and /api/landing/new-arrivals), plus the
// signed-in buyer's personalized row. Product cards render the
// fields those endpoints return and hide anything they do not.
//
// Navigation lives in lib/core/navigation/buyer_nav_bar.dart.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../core/api/buyer_api.dart';
import '../../core/data/buyer_guest_wishlist.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../widgets/home/flash_deals_card.dart';
import '../../widgets/home/home_header.dart';
import '../../widgets/home/home_theme.dart';
import '../../widgets/home/masonry_product_card.dart';
import '../../widgets/home/promo_banner.dart';
import '../../widgets/home/quick_services.dart';
import 'free_shipping_screen.dart';
import 'product_list_screen.dart';
import 'search_results_screen.dart';

class MockupHomeScreen extends StatefulWidget {
  const MockupHomeScreen({super.key, this.showNavBar = true});

  /// False when the screen is hosted by [BuyerTabShell], which owns
  /// the one shared bottom bar.
  final bool showNavBar;

  @override
  State<MockupHomeScreen> createState() => _MockupHomeScreenState();
}

class _MockupHomeScreenState extends State<MockupHomeScreen> {
  List<Map<String, dynamic>> _products = const [];
  Set<int> _wishlistIds = <int>{};
  bool _loading = true;
  String? _error;
  int _requestId = 0;

  /// Featured products refresh about every 30 minutes while the app is
  /// open, and the last answer is reused for a few minutes so opening Home
  /// again stays fast.
  static const Duration _refreshEvery = Duration(minutes: 30);
  static const Duration _cacheFor = Duration(minutes: 3);
  Timer? _refreshTimer;
  DateTime? _lastLoadedAt;

  /// Fades the product grid in after a refresh instead of snapping.
  double _gridOpacity = 1;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(_refreshEvery, (_) => _load(force: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// Featured + newest products, newest first, no duplicates — the
  /// same two public endpoints the website's Home reads.
  ///
  /// When the buyer is signed in, the row is personalized from their own
  /// searches (the new read-only endpoint) and falls back to the same public
  /// products when the history is empty.
  Future<void> _load({bool force = false}) async {
    final loadedAt = _lastLoadedAt;
    if (!force &&
        loadedAt != null &&
        _products.isNotEmpty &&
        DateTime.now().difference(loadedAt) < _cacheFor) {
      return;
    }

    final requestId = ++_requestId;

    if (mounted && _products.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final rows = await Future.wait([
        BuyerApi.instance.featuredProducts(),
        BuyerApi.instance.newArrivals(),
      ]);

      final merged = <String, Map<String, dynamic>>{};

      // Newest first (the retired New Arrivals row), then the
      // remaining curated featured picks.
      for (final product in [...rows[1], ...rows[0]]) {
        final id = (product['id'] ?? '').toString();
        if (id.isEmpty) continue;
        merged.putIfAbsent(id, () => product);
      }

      // The hearts are the website's own wishlist rows, not local taps.
      // Signed out they come from the device list that sign-in merges.
      var wishlist = <int>{};
      try {
        if (await BuyerApi.instance.hasSession()) {
          final items = await BuyerApi.instance.wishlistItems();
          wishlist = {
            for (final item in items)
              ((item['product_id'] ?? item['id']) as num?)?.toInt() ?? 0,
          }..remove(0);
        } else {
          wishlist = (await BuyerGuestWishlist.items()).toSet();
        }
      } catch (_) {
        // The catalogue still loads when the wishlist call fails.
      }

      if (!mounted || requestId != _requestId) return;

      // Signed in, try the personalized row first. Any failure keeps the
      // public Featured + newest products, so the section is never empty.
      List<Map<String, dynamic>>? personalized;
      try {
        personalized = await BuyerApi.instance.personalizedFeatured(limit: 8);
      } catch (_) {
        personalized = null;
      }

      if (!mounted || requestId != _requestId) return;

      final featuredRows = (personalized != null && personalized.isNotEmpty)
          ? personalized.take(8).toList()
          : merged.values.take(8).toList();

      setState(() {
        _products = featuredRows;
        _wishlistIds = wishlist;
        _loading = false;
        _lastLoadedAt = DateTime.now();
        _gridOpacity = 0.65;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _gridOpacity = 1);
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _error = error is BuyerApiException
            ? error.message
            : 'Could not load products. Check your connection.';
        _loading = false;
      });
    }
  }

  void _openProduct(Map<String, dynamic> product) {
    final id = buyerProductIdOf(product);
    if (id <= 0) return;
    openBuyerProduct(context, id, from: BuyerTab.home);
  }

  void _openStore(Map<String, dynamic> product) {
    final id = buyerStoreIdOf(product);
    if (id <= 0) return;
    openBuyerStore(context, id, from: BuyerTab.home);
  }

  /// Same destination the old "See all" button used.
  void _openFeaturedList() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const MockupProductListScreen(title: 'Featured Products'),
      ),
    );
  }

  /// Quick services: Flash Deals opens the Flash Deals page, Free Shipping
  /// opens the Free Shipping page, Live switches to the Live tab.
  void _onQuickService(String label) {
    if (label == 'Flash Deals') {
      openBuyerFlashDeals(context);
      return;
    }
    if (label == 'Free Shipping') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const MockupFreeShippingScreen(),
        ),
      );
      return;
    }
    if (label == 'Live') {
      openBuyerTab(context, BuyerTab.live);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label is not available in the app yet.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Saves or removes the product in the account wishlist — the same
  /// `wishlist` rows the website's /wishlist page reads.
  Future<void> _toggleWishlist(Map<String, dynamic> product) async {
    final messenger = ScaffoldMessenger.of(context);
    final id = buyerProductIdOf(product);
    if (id <= 0) return;

    if (!await BuyerApi.instance.hasSession()) {
      final saved = await BuyerGuestWishlist.toggle(id);
      if (!mounted) return;

      setState(() {
        if (saved) {
          _wishlistIds.add(id);
        } else {
          _wishlistIds.remove(id);
        }
      });

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Saved to your wishlist. Sign in to keep it.'
                : 'Removed from your wishlist.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await BuyerNavCounts.refresh();
      return;
    }

    try {
      await BuyerApi.instance.toggleWishlist(id);
      if (!mounted) return;

      final items = await BuyerApi.instance.wishlistItems();
      if (!mounted) return;

      setState(() {
        _wishlistIds = {
          for (final item in items)
            ((item['product_id'] ?? item['id']) as num?)?.toInt() ?? 0,
        }..remove(0);
      });
      await BuyerNavCounts.refresh();
    } on BuyerApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not update your wishlist. Try again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _addToCart(Map<String, dynamic> product) async {
    final messenger = ScaffoldMessenger.of(context);

    if (product['has_variants'] == true) {
      _openProduct(product);
      return;
    }

    try {
      final result = await BuyerApi.instance.addToCart(
        (product['id'] as num).toInt(),
      );
      await BuyerNavCounts.refresh();

      messenger.showSnackBar(
        SnackBar(
          content: Text(result['message']?.toString() ?? 'Added to your cart.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on BuyerApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not add this item to your cart.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Real products that are on sale feed the Flash Deals rail. When the
    // catalogue has no discounted rows, the same real products fill it so
    // the section is always visible (it shows placeholder tiles while the
    // first load is still running).
    final discounted = _products
        .where((p) => ((p['discount_percent'] as num?)?.toInt() ?? 0) > 0)
        .toList();
    final flashProducts = discounted.isNotEmpty
        ? discounted
        : (_error != null ? const <Map<String, dynamic>>[] : _products);

    return Scaffold(
      backgroundColor: HomeColors.background,
      body: RefreshIndicator(
        color: HomeColors.forest,
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            HomeHeader(
              onSearchTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const MockupSearchResultsScreen(),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: PromoBanner(onShopNow: _openFeaturedList),
            ),
            SliverToBoxAdapter(child: QuickServices(onTap: _onQuickService)),
            SliverToBoxAdapter(
              child: FlashDealsCard(
                products: flashProducts,
                onOpenProduct: _openProduct,
                onSeeAll: () => openBuyerFlashDeals(context),
              ),
            ),
            SliverToBoxAdapter(child: _buildDiscoverHeader()),
            ..._buildProductSlivers(),
            const SliverToBoxAdapter(
              child: SizedBox(height: kBuyerNavBottomPadding),
            ),
          ],
        ),
      ),
      bottomNavigationBar: widget.showNavBar
          ? const BuyerNavBar(current: BuyerTab.home)
          : null,
    );
  }

  List<Widget> _buildProductSlivers() {
    if (_loading) {
      return [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverMasonryGrid.count(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childCount: 6,
            itemBuilder: (_, index) => MasonryProductSkeleton(
              ratioIndex: index,
            ),
          ),
        ),
      ];
    }

    if (_error != null) {
      return [
        SliverToBoxAdapter(
          child: _FriendlyState(
            icon: Icons.cloud_off_rounded,
            title: 'Products could not load',
            message: _error!,
            actionLabel: 'Try again',
            onAction: _load,
          ),
        ),
      ];
    }

    if (_products.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: _FriendlyState(
            icon: Icons.inventory_2_outlined,
            title: 'No products yet',
            message:
                'New products will appear here as soon as sellers publish them.',
          ),
        ),
      ];
    }

    return [
      SliverAnimatedOpacity(
        opacity: _gridOpacity,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        sliver: SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverMasonryGrid.count(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childCount: _products.length,
            itemBuilder: (_, index) => MasonryProductCard(
              product: _products[index],
              liked: _wishlistIds.contains(buyerProductIdOf(_products[index])),
              onOpen: () => _openProduct(_products[index]),
              onOpenStore: () => _openStore(_products[index]),
              onAdd: () => _addToCart(_products[index]),
              onToggleWishlist: () => _toggleWishlist(_products[index]),
            ),
          ),
        ),
      ),
      // "See More Products" — same destination as the old "See all".
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          child: GestureDetector(
            onTap: _openFeaturedList,
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: HomeColors.hairline),
              ),
              child: Text(
                'See More Products',
                style: homeJakarta(
                  size: 12,
                  weight: FontWeight.w700,
                  color: HomeColors.forest,
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  // ── Daily Discover section header ─────────────────────────
  Widget _buildDiscoverHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_rounded,
            size: 15,
            color: HomeColors.forest,
          ),
          const SizedBox(width: 4),
          Text(
            'DAILY DISCOVER',
            style: homeJakarta(
              size: 12,
              weight: FontWeight.w800,
              letterSpacing: 0.9,
              color: HomeColors.forest,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              'Personalized for you',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: homeJakarta(size: 11, color: HomeColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Loading / empty / error states ──────────────────────────
class _FriendlyState extends StatelessWidget {
  const _FriendlyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: HomeColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HomeColors.hairlineSoft),
        ),
        child: Column(
          children: [
            Icon(icon, size: 32, color: HomeColors.forest),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: homePlayfair(size: 18),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: homeJakarta(
                size: 12,
                color: HomeColors.inkSoft,
                height: 1.5,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: HomeColors.forest,
                  side: const BorderSide(color: HomeColors.forest),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  actionLabel!,
                  style: homeJakarta(
                    size: 12,
                    weight: FontWeight.w600,
                    color: HomeColors.forest,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
