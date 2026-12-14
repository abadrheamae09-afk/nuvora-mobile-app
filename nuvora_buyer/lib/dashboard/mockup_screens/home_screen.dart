// ============================================================
// home_screen.dart
// Buyer home screen (Stitch "Curated Marketplace" redesign).
//
// Products are REAL: the Featured row is loaded from the same
// public endpoints the buyer website uses
// (/api/landing/featured and /api/landing/new-arrivals, newest
// first, no duplicates). The retired "New Arrivals" section lives
// inside Featured Products now.
//
// DESIGN-ONLY CHANGE: all loading, wishlist, add-to-cart and
// navigation logic is the same as before. Only the visuals changed:
// solid forest-green rounded header with search pill, gradient promo
// banner with dots, quick-service icon grid, flash-deals rail,
// sticky category pills and the new 2-column product cards.
//
// Navigation lives in lib/core/navigation/buyer_nav_bar.dart.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api/buyer_api.dart';
import '../../core/data/buyer_guest_wishlist.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';
import '../../core/widgets/buyer_top_actions.dart';
import 'product_list_screen.dart';
import 'search_results_screen.dart';

// ── Design tokens for this screen (from the redesign) ───────
class _HColors {
  static const background = Color(0xFFF4F2EE); // warm canvas
  static const forest = Color(0xFF163826); // header, primary buttons
  static const forestDeep = Color(0xFF072417); // primary
  static const forestMid = Color(0xFF1A442E);
  static const brown = Color(0xFF7D562D); // secondary
  static const primaryFixed = Color(0xFFCAEAD4);
  static const card = Colors.white;
  static const imageBg = Color(0xFFF5F3EF);
  static const searchFill = Color(0xFFF5F3EF);
  static const ink = Color(0xFF1B1C1A);
  static const inkSoft = Color(0xFF424843);
  static const outline = Color(0xFF727973);
  static const outlineSoft = Color(0xFFC2C8C2);
  static const border = Color(0x80C2C8C2); // outline-variant 50%
  static const borderSoft = Color(0x66C2C8C2); // outline-variant 40%
  static const coral = Color(0xFFEE4D2D); // prices, badges, flash
  static const amber = Color(0xFFFBBF24);
  static const stone900 = Color(0xFF1C1917);
  static const emerald = Color(0xFF047857);
  static const orange100 = Color(0xFFFFEDD5);
  static const orange400 = Color(0xFFFB923C);
  static const shadow = Color(0x14163826); // soft forest shadow
}

TextStyle _jakarta({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _HColors.ink,
  double? letterSpacing,
  double? height,
}) =>
    GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );

TextStyle _playfair({
  double size = 22,
  FontWeight weight = FontWeight.w600,
  Color color = _HColors.forestDeep,
  double? letterSpacing,
  double? height,
}) =>
    GoogleFonts.playfairDisplay(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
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

int _soldOf(Map<String, dynamic> product) {
  final raw = product['sold_count'] ?? product['sold'];
  return raw is num ? raw.toInt() : 0;
}

String _soldShort(int sold) {
  if (sold <= 0) return '';
  if (sold >= 1000) {
    final k = sold / 1000;
    return '${k.toStringAsFixed(1)}k pcs sold';
  }
  return '$sold pcs sold';
}

const List<Map<String, dynamic>> _banners = [
  {
    'tag': 'Super Sale',
    'title': 'Super Sale 11.11',
    'subtitle': 'Up to 80% off storewide',
  },
  {
    'tag': 'Free Shipping',
    'title': 'Free Shipping',
    'subtitle': 'No minimum purchase required',
  },
  {
    'tag': 'Curated Pick',
    'title': 'Featured Products',
    'subtitle': 'Handpicked from our sellers',
  },
];

/// Responsive product grid. Each card's image is square, so the cell height
/// is the computed card width plus the text block below it. Deriving both
/// from the real screen width (instead of one fixed aspect ratio) stops the
/// cards from overflowing on narrow phones, wide tablets and large-text
/// settings.
SliverGridDelegateWithFixedCrossAxisCount _productGridDelegate(
    BuildContext context) {
  final media = MediaQuery.of(context);
  final columns = media.size.width >= 700 ? 3 : 2;
  const padding = 12.0;
  const spacing = 10.0;
  final cardWidth =
      (media.size.width - padding * 2 - spacing * (columns - 1)) / columns;
  final textScale = media.textScaler.scale(1).clamp(1.0, 2.0);

  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    mainAxisSpacing: spacing,
    crossAxisSpacing: spacing,
    mainAxisExtent: cardWidth + 126.0 * textScale,
  );
}

class MockupHomeScreen extends StatefulWidget {
  const MockupHomeScreen({super.key, this.showNavBar = true});

  /// False when the screen is hosted by [BuyerTabShell], which owns
  /// the one shared bottom bar.
  final bool showNavBar;

  @override
  State<MockupHomeScreen> createState() => _MockupHomeScreenState();
}

class _MockupHomeScreenState extends State<MockupHomeScreen> {
  final PageController _bannerCtrl = PageController();
  final ValueNotifier<int> _bannerIndex = ValueNotifier<int>(0);

  List<Map<String, dynamic>> _products = const [];
  Set<int> _wishlistIds = <int>{};
  bool _loading = true;
  String? _error;
  int _requestId = 0;

  /// The Featured row refreshes about every 30 minutes while the app is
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
    _bannerCtrl.dispose();
    _bannerIndex.dispose();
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
        builder: (_) => const MockupProductListScreen(
          title: 'Featured Products',
        ),
      ),
    );
  }

  /// Design-only entries (quick services, category pills) that have no
  /// screen in the app yet. Nothing is navigated, nothing is called.
  void _comingSoon(String label) {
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
          content: Text(saved
              ? 'Saved to your wishlist. Sign in to keep it.'
              : 'Removed from your wishlist.'),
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
      final result =
          await BuyerApi.instance.addToCart((product['id'] as num).toInt());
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
    // Real products that are on sale feed the Flash Deals rail.
    final flashProducts = _loading || _error != null
        ? const <Map<String, dynamic>>[]
        : _products
            .where((p) => ((p['discount_percent'] as num?)?.toInt() ?? 0) > 0)
            .toList();

    return Scaffold(
      backgroundColor: _HColors.background,
      body: RefreshIndicator(
        color: _HColors.forest,
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            _buildTopBar(),
            SliverToBoxAdapter(child: _buildBanners()),
            SliverToBoxAdapter(child: _buildServices()),
            if (flashProducts.isNotEmpty)
              SliverToBoxAdapter(child: _buildFlashDeals(flashProducts)),
            SliverPersistentHeader(
              pinned: true,
              delegate: _PillsDelegate(
                labels: const [
                  'Featured',
                  '🔥 Trending',
                  '👗 Fashion',
                  '✨ Beauty',
                  '🎧 Gadgets',
                  '🏡 Home',
                ],
                onTap: _comingSoon,
              ),
            ),
            SliverToBoxAdapter(child: _buildFeaturedHeader()),
            ..._buildProductSlivers(),
            SliverToBoxAdapter(child: _buildMerchantsTeaser()),
          ],
        ),
      ),
      bottomNavigationBar:
          widget.showNavBar ? const BuyerNavBar(current: BuyerTab.home) : null,
    );
  }

  List<Widget> _buildProductSlivers() {
    if (_loading) {
      return [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (_, __) => const _ProductSkeleton(),
              childCount: 4,
            ),
            gridDelegate: _productGridDelegate(context),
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
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (_, index) => _LiveProductCard(
                product: _products[index],
                liked: _wishlistIds.contains(buyerProductIdOf(_products[index])),
                onOpen: () => _openProduct(_products[index]),
                onOpenStore: () => _openStore(_products[index]),
                onAdd: () => _addToCart(_products[index]),
                onToggleWishlist: () => _toggleWishlist(_products[index]),
              ),
              childCount: _products.length,
            ),
            gridDelegate: _productGridDelegate(context),
          ),
        ),
      ),
      // "See More Products" — same destination as the old "See all".
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
          child: GestureDetector(
            onTap: _openFeaturedList,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _HColors.outlineSoft),
              ),
              child: Text(
                'See More Products',
                style: _jakarta(
                  size: 12,
                  weight: FontWeight.w700,
                  color: _HColors.forestDeep,
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  // ── Solid forest-green header: row 1 = brand + actions,
  //    row 2 = full-width search pill ─────────────────────────
  Widget _buildTopBar() {
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      backgroundColor: _HColors.forest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shadowColor: _HColors.shadow,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      toolbarHeight: 56,
      titleSpacing: 12,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.shopping_bag_outlined,
              size: 24, color: Color(0xFFA7F3D0)),
          const SizedBox(width: 8),
          Text(
            'NUVORA',
            style: _playfair(
              size: 24,
              weight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 2.4,
              height: 1.0,
            ),
          ),
        ],
      ),
      actions: const [
        BuyerTopActions(iconColor: Colors.white),
        SizedBox(width: 4),
      ],
      // Row 2: the search pill, with the redesign's big gap above it and
      // green space below. To make the header longer or shorter, change
      // the 92 below together with the padding (22 + 40 + 30 = 92).
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(92),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 22, 12, 30),
          child: _buildSearch(),
        ),
      ),
    );
  }

  // ── Search pill (full width, inside the header) ───────────
  Widget _buildSearch() {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MockupSearchResultsScreen()),
      ),
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          children: [
            const SizedBox(width: 14),
            const Icon(Icons.search_rounded,
                color: _HColors.outline, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Search products & stores...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _jakarta(size: 13, color: _HColors.outline),
              ),
            ),
            const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }

  // ── Promo banners: forest → brown gradient with dots ──────
  Widget _buildBanners() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SizedBox(
        height: 128,
        child: PageView.builder(
          controller: _bannerCtrl,
          itemCount: _banners.length,
          onPageChanged: (i) => _bannerIndex.value = i,
          itemBuilder: (_, i) {
            final b = _banners[i];
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    _HColors.forestDeep,
                    _HColors.forestMid,
                    _HColors.brown,
                  ],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: _HColors.shadow,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  // Soft glow, bottom right
                  Positioned(
                    right: -30,
                    bottom: -34,
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0x33FFCA98),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _HColors.coral,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.local_fire_department_rounded,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      (b['tag'] as String).toUpperCase(),
                                      style: _jakarta(
                                        size: 9,
                                        weight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                b['title'] as String,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: _playfair(
                                  size: 17,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                b['subtitle'] as String,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: _jakarta(
                                  size: 11,
                                  color: const Color(0xCCFFFFFF),
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _openFeaturedList,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _HColors.amber,
                              borderRadius: BorderRadius.circular(99),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Shop Now',
                                  style: _jakarta(
                                    size: 12,
                                    weight: FontWeight.w700,
                                    color: _HColors.stone900,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                const Icon(Icons.arrow_forward_rounded,
                                    size: 13, color: _HColors.stone900),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Pagination dots
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: ValueListenableBuilder<int>(
                      valueListenable: _bannerIndex,
                      builder: (_, current, __) => Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var d = 0; d < _banners.length; d++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              width: d == current ? 16 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: d == current
                                    ? Colors.white
                                    : const Color(0x66FFFFFF),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ── Quick service icons ───────────────────────────────────
  Widget _buildServices() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
        decoration: BoxDecoration(
          color: _HColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _HColors.borderSoft),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ServiceItem(
                icon: Icons.bolt_rounded,
                label: 'Flash Deals',
                badge: 'HOT',
                badgeColor: _HColors.coral,
                fg: const Color(0xFFD97706),
                bg: const Color(0xFFFFFBEB),
                border: const Color(0x99FDE68A),
                onTap: () => _comingSoon('Flash Deals'),
              ),
            ),
            Expanded(
              child: _ServiceItem(
                icon: Icons.local_shipping_outlined,
                label: 'Free Shipping',
                badge: '₱0',
                badgeColor: const Color(0xFF059669),
                fg: _HColors.emerald,
                bg: const Color(0xFFECFDF5),
                border: const Color(0x99A7F3D0),
                onTap: () => _comingSoon('Free Shipping'),
              ),
            ),
            Expanded(
              child: _ServiceItem(
                icon: Icons.confirmation_number_outlined,
                label: 'Vouchers',
                badge: '50%',
                badgeColor: _HColors.coral,
                fg: const Color(0xFFEA580C),
                bg: const Color(0xFFFFF7ED),
                border: const Color(0x99FED7AA),
                onTap: () => _comingSoon('Vouchers'),
              ),
            ),
            Expanded(
              child: _ServiceItem(
                icon: Icons.verified_outlined,
                label: 'Nuvora Mall',
                badge: 'MALL',
                badgeColor: const Color(0xFFDC2626),
                fg: const Color(0xFFDC2626),
                bg: const Color(0xFFFEF2F2),
                border: const Color(0x99FECACA),
                onTap: () => _comingSoon('Nuvora Mall'),
              ),
            ),
            Expanded(
              child: _ServiceItem(
                icon: Icons.storefront_outlined,
                label: 'Supermarket',
                fg: const Color(0xFF0F766E),
                bg: const Color(0xFFF0FDFA),
                border: const Color(0x9999F6E4),
                onTap: () => _comingSoon('Supermarket'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Flash Deals rail (real products that have a discount) ─
  Widget _buildFlashDeals(List<Map<String, dynamic>> items) {
    final textScale =
        MediaQuery.of(context).textScaler.scale(1).clamp(1.0, 2.0);
    const cardWidth = 112.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          color: _HColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _HColors.borderSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bolt_rounded,
                    size: 18, color: _HColors.coral),
                Text(
                  'FLASH DEALS',
                  style: _jakarta(
                    size: 14,
                    weight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: _HColors.coral,
                  ),
                ),
                const SizedBox(width: 8),
                const _FlashCountdown(),
                const Spacer(),
                GestureDetector(
                  onTap: _openFeaturedList,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See All',
                        style: _jakarta(
                          size: 12,
                          weight: FontWeight.w600,
                          color: _HColors.outline,
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          size: 16, color: _HColors.outline),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: _HColors.borderSoft),
            const SizedBox(height: 10),
            SizedBox(
              height: cardWidth + 74.0 * textScale,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _FlashCard(
                  width: cardWidth,
                  product: items[i],
                  onTap: () => _openProduct(items[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Featured Products section header ──────────────────────
  Widget _buildFeaturedHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded,
              size: 15, color: _HColors.forest),
          const SizedBox(width: 4),
          Text(
            'FEATURED PRODUCTS',
            style: _jakarta(
              size: 12,
              weight: FontWeight.w800,
              letterSpacing: 0.9,
              color: _HColors.forest,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              'Handpicked from our sellers',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _jakarta(size: 11, color: _HColors.outline),
            ),
          ),
        ],
      ),
    );
  }

  // ── Certified merchants teaser ────────────────────────────
  Widget _buildMerchantsTeaser() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 28),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _HColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _HColors.borderSoft),
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: _HColors.forest,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.verified_outlined,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Certified Independent Merchants',
                        style: _playfair(size: 17, height: 1.3),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Every vendor is personally vetted for authentic '
                        'craftsmanship and ethical sourcing.',
                        style: _jakarta(
                          size: 12,
                          color: _HColors.inkSoft,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Open a product to visit its store — a store directory is '
                    'not available in the app yet.',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _HColors.forestDeep,
                side: const BorderSide(color: _HColors.forestDeep),
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              ),
              child: Text(
                'Explore Directory',
                style: _jakarta(
                  size: 12,
                  weight: FontWeight.w600,
                  color: _HColors.forestDeep,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sticky category pills ───────────────────────────────────
class _PillsDelegate extends SliverPersistentHeaderDelegate {
  const _PillsDelegate({required this.labels, required this.onTap});

  final List<String> labels;
  final ValueChanged<String> onTap;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: const Color(0xF2F4F2EE),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final active = i == 0;
          return GestureDetector(
            onTap: active ? null : () => onTap(labels[i]),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: active ? _HColors.forest : Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: active
                    ? null
                    : Border.all(color: const Color(0x99C2C8C2)),
              ),
              child: Text(
                labels[i],
                style: _jakarta(
                  size: 12,
                  weight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? Colors.white : _HColors.inkSoft,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PillsDelegate oldDelegate) =>
      oldDelegate.labels != labels || oldDelegate.onTap != onTap;
}

// ── Quick service tile (rounded icon box + corner badge) ────
class _ServiceItem extends StatelessWidget {
  const _ServiceItem({
    required this.icon,
    required this.label,
    required this.fg,
    required this.bg,
    required this.border,
    required this.onTap,
    this.badge,
    this.badgeColor = _HColors.coral,
  });

  final IconData icon;
  final String label;
  final String? badge;
  final Color badgeColor;
  final Color fg;
  final Color bg;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Icon(icon, size: 24, color: fg),
              ),
              if (badge != null)
                Positioned(
                  top: -6,
                  right: -8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge!,
                      style: _jakarta(
                        size: 8,
                        weight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: _jakarta(
              size: 11,
              weight: FontWeight.w500,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Flash countdown (counts down to the end of today) ───────
class _FlashCountdown extends StatefulWidget {
  const _FlashCountdown();

  @override
  State<_FlashCountdown> createState() => _FlashCountdownState();
}

class _FlashCountdownState extends State<_FlashCountdown> {
  Timer? _timer;
  Duration _left = _untilMidnight();

  static Duration _untilMidnight() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 1).difference(now);
  }

  @override
  void initState() {
    super.initState();
    // Only this tiny widget rebuilds each second, not the whole screen.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left = _untilMidnight());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Widget _box(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: _HColors.stone900,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          text,
          style: _jakarta(
            size: 10,
            weight: FontWeight.w700,
            color: Colors.white,
            height: 1.2,
          ),
        ),
      );

  Widget _colon() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(
          ':',
          style: _jakarta(
            size: 10,
            weight: FontWeight.w700,
            color: _HColors.stone900,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final h = _left.inHours;
    final m = _left.inMinutes.remainder(60);
    final s = _left.inSeconds.remainder(60);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _box(_two(h)),
        _colon(),
        _box(_two(m)),
        _colon(),
        _box(_two(s)),
      ],
    );
  }
}

// ── Flash deal card (real product, discount tab, stock bar) ─
class _FlashCard extends StatelessWidget {
  const _FlashCard({
    required this.width,
    required this.product,
    required this.onTap,
  });

  final double width;
  final Map<String, dynamic> product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = product['name']?.toString() ?? 'Product';
    final image = product['image']?.toString() ?? '';
    final price = product['price'];
    final oldPrice = product['old_price'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;

    final barLabel = stock <= 0
        ? 'SOLD OUT'
        : stock <= 5
            ? 'ONLY $stock LEFT'
            : 'IN STOCK';
    final barFill = stock <= 0
        ? 1.0
        : stock <= 5
            ? 1.0
            : stock <= 20
                ? 0.85
                : 0.7;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: width,
              height: width,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: _HColors.imageBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _HColors.borderSoft),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: BuyerProductImage(
                      url: image,
                      label: name,
                      iconSize: 32,
                      backgroundColor: _HColors.imageBg,
                      placeholderColor: _HColors.outlineSoft,
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: const BoxDecoration(
                        color: _HColors.amber,
                        borderRadius:
                            BorderRadius.only(bottomLeft: Radius.circular(8)),
                      ),
                      child: Text(
                        '-$discount%',
                        style: _jakarta(
                          size: 10,
                          weight: FontWeight.w800,
                          color: _HColors.stone900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              price is num ? _money(price) : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _jakarta(
                size: 12,
                weight: FontWeight.w800,
                color: _HColors.coral,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              oldPrice is num && price is num && oldPrice > price
                  ? _money(oldPrice)
                  : ' ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _jakarta(size: 10, color: _HColors.outline, height: 1.1)
                  .copyWith(decoration: TextDecoration.lineThrough),
            ),
            const SizedBox(height: 4),
            Container(
              height: 14,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: _HColors.orange100,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: barFill,
                      heightFactor: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          gradient: stock <= 0
                              ? const LinearGradient(
                                  colors: [
                                    _HColors.outlineSoft,
                                    _HColors.outline,
                                  ],
                                )
                              : const LinearGradient(
                                  colors: [
                                    _HColors.orange400,
                                    _HColors.coral,
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    barLabel,
                    maxLines: 1,
                    style: _jakarta(
                      size: 8,
                      weight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.2,
                      height: 1.0,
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
}

// ── Live product card (real image, store, name, price, stock) ─
class _LiveProductCard extends StatefulWidget {
  const _LiveProductCard({
    required this.product,
    required this.liked,
    required this.onOpen,
    required this.onOpenStore,
    required this.onAdd,
    required this.onToggleWishlist,
  });

  final Map<String, dynamic> product;
  final bool liked;
  final VoidCallback onOpen;
  final VoidCallback onOpenStore;
  final Future<void> Function() onAdd;
  final Future<void> Function() onToggleWishlist;

  @override
  State<_LiveProductCard> createState() => _LiveProductCardState();
}

class _LiveProductCardState extends State<_LiveProductCard> {
  bool _liking = false;
  bool _adding = false;

  Map<String, dynamic>? get _store {
    final store = widget.product['store'];
    return store is Map ? Map<String, dynamic>.from(store) : null;
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final name = product['name']?.toString() ?? 'Product';
    final image = product['image']?.toString() ?? '';
    final price = product['price'];
    final oldPrice = product['old_price'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;
    final storeName = _store?['name']?.toString() ?? 'NUVORA Store';

    final stockLabel = stock <= 0
        ? 'Sold out'
        : stock <= 5
            ? 'Only $stock left'
            : 'In stock';

    return GestureDetector(
      onTap: widget.onOpen,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _HColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _HColors.border),
          boxShadow: const [
            BoxShadow(
              color: _HColors.shadow,
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      color: _HColors.imageBg,
                      child: BuyerProductImage(
                        url: image,
                        label: name,
                        iconSize: 40,
                        backgroundColor: _HColors.imageBg,
                        placeholderColor: _HColors.outlineSoft,
                      ),
                    ),
                  ),
                  // Sold-out tag (top left)
                  if (stock <= 0)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _HColors.stone900,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'SOLD OUT',
                          style: _jakarta(
                            size: 9,
                            weight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  // Amber discount tab (top right)
                  if (discount > 0)
                    Positioned(
                      top: 0,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 4),
                        decoration: const BoxDecoration(
                          color: _HColors.amber,
                          borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(4)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$discount%',
                              style: _jakarta(
                                size: 9,
                                weight: FontWeight.w800,
                                color: _HColors.stone900,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              'OFF',
                              style: _jakarta(
                                size: 7,
                                weight: FontWeight.w800,
                                color: _HColors.stone900,
                                height: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Wishlist heart (bottom right, same action as before)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: _liking
                          ? null
                          : () async {
                              setState(() => _liking = true);
                              await widget.onToggleWishlist();
                              if (mounted) setState(() => _liking = false);
                            },
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x2E163826),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          widget.liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 17,
                          color: widget.liked
                              ? _HColors.coral
                              : _HColors.inkSoft,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: widget.onOpenStore,
                          child: Text(
                            storeName.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _jakarta(
                              size: 10,
                              weight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: _HColors.brown,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _jakarta(
                            size: 12,
                            weight: FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: Text(
                                price is num ? _money(price) : '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _jakarta(
                                  size: 14,
                                  weight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  color: _HColors.coral,
                                ),
                              ),
                            ),
                            if (oldPrice is num &&
                                price is num &&
                                oldPrice > price) ...[
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _money(oldPrice),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _jakarta(
                                    size: 10,
                                    color: _HColors.outline,
                                  ).copyWith(
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                stockLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _jakarta(
                                  size: 10,
                                  weight: FontWeight.w600,
                                  color: stock <= 0
                                      ? _HColors.coral
                                      : _HColors.emerald,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: stock <= 0 || _adding
                                  ? null
                                  : () async {
                                      setState(() => _adding = true);
                                      await widget.onAdd();
                                      if (mounted) {
                                        setState(() => _adding = false);
                                      }
                                    },
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: stock <= 0
                                      ? _HColors.searchFill
                                      : _HColors.forest,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.add_shopping_cart_rounded,
                                  size: 14,
                                  color: stock <= 0
                                      ? _HColors.outlineSoft
                                      : Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_soldOf(product) > 0) ...[
                          const SizedBox(height: 2),
                          Text(
                            _soldShort(_soldOf(product)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _jakarta(
                              size: 9,
                              color: _HColors.outline,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Loading / empty / error states ──────────────────────────
class _ProductSkeleton extends StatelessWidget {
  const _ProductSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _HColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _HColors.border),
      ),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: const BoxDecoration(
                color: _HColors.imageBg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 8, width: 70, color: _HColors.searchFill),
                const SizedBox(height: 8),
                Container(height: 10, color: _HColors.searchFill),
                const SizedBox(height: 6),
                Container(height: 10, width: 90, color: _HColors.searchFill),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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
          color: _HColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _HColors.borderSoft),
        ),
        child: Column(
          children: [
            Icon(icon, size: 32, color: _HColors.forest),
            const SizedBox(height: 10),
            Text(title, style: _playfair(size: 18)),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: _jakarta(size: 12, color: _HColors.inkSoft, height: 1.5),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _HColors.forestDeep,
                  side: const BorderSide(color: _HColors.forestDeep),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  actionLabel!,
                  style: _jakarta(
                    size: 12,
                    weight: FontWeight.w600,
                    color: _HColors.forestDeep,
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