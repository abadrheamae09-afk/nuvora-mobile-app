// ============================================================
// flash_deals_screen.dart
// Flash Deals page — a child of Home (Home stays active in the
// bottom bar). Sticky header, live time-slot tabs card, category
// pills and a 2-column masonry feed of real products.
//
// Data comes from the same public landing endpoints the Home
// screen uses. Every interaction (product tap, wishlist heart,
// add to cart, cart badge) uses the existing buyer API and
// navigation helpers.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api/buyer_api.dart';
import '../../core/data/buyer_guest_wishlist.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../widgets/home/flash_deal_product_card.dart';
import 'cart_screen.dart';

class _FColors {
  static const cream = FlashDealColors.cream;
  static const card = FlashDealColors.card;
  static const forest = FlashDealColors.forest;
  static const bronze = FlashDealColors.bronze;
  static const red = FlashDealColors.red;
  static const border = FlashDealColors.border;
  static const ink = FlashDealColors.ink;
  static const muted = FlashDealColors.muted;
}

TextStyle _jakarta({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _FColors.ink,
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
  double size = 18,
  FontWeight weight = FontWeight.w700,
  Color color = _FColors.forest,
  double? letterSpacing,
}) =>
    GoogleFonts.playfairDisplay(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
    );

class _Slot {
  const _Slot(this.time, this.status, this.hour);
  final String time;
  final String status;
  final int hour;
}

class MockupFlashDealsScreen extends StatefulWidget {
  const MockupFlashDealsScreen({super.key});

  @override
  State<MockupFlashDealsScreen> createState() =>
      _MockupFlashDealsScreenState();
}

class _MockupFlashDealsScreenState extends State<MockupFlashDealsScreen> {
  static const List<_Slot> _slots = [
    _Slot('10:00', 'Ongoing', 10),
    _Slot('14:00', 'Coming Soon', 14),
    _Slot('18:00', 'Coming Soon', 18),
    _Slot('21:00', 'Coming Soon', 21),
  ];
  static const List<String> _categories = [
    'All',
    'Fashion',
    'Beauty',
    'Audio & Tech',
    'Home & Living',
  ];

  List<Map<String, dynamic>> _products = const [];
  Set<int> _wishlistIds = <int>{};
  bool _loading = true;
  String? _error;
  int _requestId = 0;
  int _slotIndex = 0;
  int _categoryIndex = 0;
  DateTime _now = DateTime.now();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final rows = await Future.wait([
        BuyerApi.instance.featuredProducts(),
        BuyerApi.instance.newArrivals(),
        BuyerApi.instance.bestSellers(),
        BuyerApi.instance.hotProducts(),
      ]);

      final merged = <String, Map<String, dynamic>>{};
      for (final row in rows) {
        for (final product in row) {
          final id = (product['id'] ?? '').toString();
          if (id.isEmpty) continue;
          merged.putIfAbsent(id, () => product);
        }
      }

      final all = merged.values.toList();
      // Discounted products first, then the rest of the real catalogue.
      all.sort((a, b) {
        final da = (a['discount_percent'] as num?)?.toInt() ?? 0;
        final db = (b['discount_percent'] as num?)?.toInt() ?? 0;
        return db.compareTo(da);
      });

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
      setState(() {
        _products = all;
        _wishlistIds = wishlist;
        _loading = false;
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

  Future<bool> _addToCart(Map<String, dynamic> product) async {
    final messenger = ScaffoldMessenger.of(context);
    final id = buyerProductIdOf(product);
    if (id <= 0) return false;

    if (product['has_variants'] == true) {
      _openProduct(product);
      return false;
    }

    try {
      final result = await BuyerApi.instance.addToCart(id);
      await BuyerNavCounts.refresh();
      messenger.showSnackBar(
        SnackBar(
          content: Text(result['message']?.toString() ?? 'Added to your cart.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return true;
    } on BuyerApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not add this item to your cart.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
  }

  // ── Category filtering ────────────────────────────────────
  static const Map<String, List<String>> _categoryKeywords = {
    'Fashion': [
      'dress',
      'shirt',
      'hoodie',
      'jacket',
      'jeans',
      'pants',
      'skirt',
      'shoe',
      'sneaker',
      'bag',
      'watch',
      'cap',
      'sock',
      'blouse',
      'cardigan',
      'apparel',
      'fashion',
      'knit',
      'button',
      'coat',
      'short',
      'top',
    ],
    'Beauty': [
      'serum',
      'skin',
      'cream',
      'lip',
      'makeup',
      'perfume',
      'lotion',
      'cleanser',
      'toner',
      'moistur',
      'shampoo',
      'beauty',
      'cosmetic',
      'mask',
      'sun',
      'brush',
      'oil',
      'glow',
      'body',
      'hair',
    ],
    'Audio & Tech': [
      'earbud',
      'earphone',
      'headphone',
      'speaker',
      'charger',
      'cable',
      'phone',
      'laptop',
      'keyboard',
      'mouse',
      'smartwatch',
      'watch',
      'tech',
      'audio',
      'bluetooth',
      'power',
      'camera',
      'usb',
      'wireless',
      'pro',
      'buds',
    ],
    'Home & Living': [
      'mug',
      'cup',
      'lamp',
      'pillow',
      'blanket',
      'towel',
      'kitchen',
      'bottle',
      'vase',
      'decor',
      'chair',
      'table',
      'storage',
      'organizer',
      'curtain',
      'rug',
      'candle',
      'pot',
      'pan',
      'home',
      'living',
      'ceramic',
      'pour',
      'set',
    ],
  };

  bool _matchesCategory(Map<String, dynamic> product, String category) {
    if (category == 'All') return true;
    final keywords = _categoryKeywords[category] ?? const <String>[];
    final rawCategory = (product['category'] ??
            product['category_name'] ??
            product['category_slug'] ??
            '')
        .toString()
        .toLowerCase();
    final text = '${product['name'] ?? ''} $rawCategory'.toLowerCase();
    return keywords.any((k) => text.contains(k));
  }

  // ── Time slots ────────────────────────────────────────────
  Duration _remainingForSlot(int index, DateTime now) {
    final slot = _slots[index];
    // The 10:00 ongoing slot ends at the next slot boundary (14:00).
    final endHour = index == 0 ? 14 : slot.hour;
    var target = DateTime(now.year, now.month, now.day, endHour);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    var diff = target.difference(now);
    if (diff.isNegative) diff = Duration.zero;
    return diff;
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _clock(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    return '${_two(h)}:${_two(m)}:${_two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final category = _categories[_categoryIndex];
    final filtered = _products
        .where((p) => _matchesCategory(p, category))
        .toList();
    final remaining = _remainingForSlot(_slotIndex, _now);

    return Scaffold(
      backgroundColor: _FColors.cream,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: RefreshIndicator(
            color: _FColors.forest,
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                _buildHeader(),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: _buildSlotsCard(remaining),
                  ),
                ),
                SliverToBoxAdapter(child: _buildCategoryPills()),
                SliverToBoxAdapter(child: _buildCuratedHeader(filtered.length)),
                ..._buildGrid(filtered, remaining),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: const BuyerNavBar(current: BuyerTab.home),
    );
  }

  // ── Sticky header ─────────────────────────────────────────
  Widget _buildHeader() {
    return SliverAppBar(
      pinned: true,
      backgroundColor: _FColors.cream,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: const Color(0x1F072417),
      foregroundColor: _FColors.forest,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded, color: _FColors.forest),
      ),
      centerTitle: true,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, size: 20, color: _FColors.red),
          const SizedBox(width: 4),
          Text(
            'FLASH DEALS',
            maxLines: 1,
            style: _playfair(
              size: 16,
              weight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
      actions: const [_CartAction(), SizedBox(width: 4)],
    );
  }

  // ── Time-slot tabs card ───────────────────────────────────
  Widget _buildSlotsCard(Duration remaining) {
    final selected = _slots[_slotIndex];
    final label = _slotIndex == 0
        ? 'ONGOING • ${selected.time}'
        : 'COMING SOON • ${selected.time}';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: _FColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _FColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12072417),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: _FColors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _jakarta(
                          size: 11,
                          weight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: _FColors.forest,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ENDS IN',
                    style: _jakarta(
                      size: 7.5,
                      weight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: _FColors.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _countdownBoxes(_clock(remaining)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: _FColors.border),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < _slots.length; i++)
                Expanded(child: _buildSlotTile(i, i == _slotIndex)),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _countdownBoxes(String clock) {
    final parts = clock.split(':');
    final children = <Widget>[];
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: Text(
              ':',
              style: _jakarta(
                size: 10,
                weight: FontWeight.w800,
                color: _FColors.forest,
              ),
            ),
          ),
        );
      }
      children.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: _FColors.forest,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            parts[i],
            style: _jakarta(
              size: 10,
              weight: FontWeight.w800,
              color: Colors.white,
              height: 1.1,
            ),
          ),
        ),
      );
    }
    return children;
  }

  Widget _buildSlotTile(int index, bool active) {
    final slot = _slots[index];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _slotIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _FColors.forest : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? _FColors.forest : _FColors.border,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                slot.time,
                maxLines: 1,
                style: _jakarta(
                  size: 13,
                  weight: FontWeight.w800,
                  color: active ? Colors.white : _FColors.ink,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                slot.status.toUpperCase(),
                maxLines: 1,
                style: _jakarta(
                  size: 7.5,
                  weight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: active
                      ? Colors.white.withAlpha(220)
                      : _FColors.muted,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Category pills ────────────────────────────────────────
  Widget _buildCategoryPills() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
      child: Row(
        children: [
          for (var i = 0; i < _categories.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            _buildPill(i),
          ],
        ],
      ),
    );
  }

  Widget _buildPill(int index) {
    final active = index == _categoryIndex;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _categoryIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _FColors.forest : _FColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? _FColors.forest : _FColors.border,
          ),
        ),
        child: Text(
          _categories[index],
          maxLines: 1,
          style: _jakarta(
            size: 11,
            weight: FontWeight.w600,
            color: active ? Colors.white : _FColors.muted,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  // ── Curated row header ────────────────────────────────────
  Widget _buildCuratedHeader(int count) {
    if (_loading || _error != null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Curated steals ending soon',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _jakarta(
                size: 11,
                weight: FontWeight.w600,
                color: _FColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count FEATURED',
            style: _jakarta(
              size: 9,
              weight: FontWeight.w800,
              letterSpacing: 0.6,
              color: _FColors.bronze,
            ),
          ),
        ],
      ),
    );
  }

  // ── Masonry grid ──────────────────────────────────────────
  List<Widget> _buildGrid(
    List<Map<String, dynamic>> filtered,
    Duration remaining,
  ) {
    if (_loading) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, kBuyerNavBottomPadding),
          sliver: SliverMasonryGrid.count(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childCount: 6,
            itemBuilder: (_, index) =>
                FlashDealProductSkeleton(ratioIndex: index),
          ),
        ),
      ];
    }

    if (_error != null) {
      return [
        SliverToBoxAdapter(
          child: _buildState(
            icon: Icons.cloud_off_rounded,
            title: 'Flash Deals could not load',
            message: _error!,
            actionLabel: 'Try again',
            onAction: _load,
          ),
        ),
        const SliverToBoxAdapter(
          child: SizedBox(height: kBuyerNavBottomPadding),
        ),
      ];
    }

    if (filtered.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildState(
            icon: Icons.inventory_2_outlined,
            title: 'No flash deals here yet',
            message: _products.isEmpty
                ? 'New deals will appear as soon as sellers publish them.'
                : 'Try another category to see more products.',
          ),
        ),
        const SliverToBoxAdapter(
          child: SizedBox(height: kBuyerNavBottomPadding),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, kBuyerNavBottomPadding),
        sliver: SliverMasonryGrid.count(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childCount: filtered.length,
          itemBuilder: (_, index) {
            final product = filtered[index];
            final id = buyerProductIdOf(product);
            final extraSeconds = id.abs() % 181;
            final endsIn = remaining + Duration(seconds: extraSeconds);
            return FlashDealProductCard(
              product: product,
              liked: _wishlistIds.contains(id),
              endsIn: endsIn,
              onOpen: () => _openProduct(product),
              onToggleWishlist: () => _toggleWishlist(product),
              onAdd: () => _addToCart(product),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildState({
    required IconData icon,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _FColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _FColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, size: 32, color: _FColors.forest),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: _playfair(size: 18),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: _jakarta(
                size: 12,
                color: _FColors.muted,
                height: 1.5,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _FColors.forest,
                  side: const BorderSide(color: _FColors.forest),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  actionLabel,
                  style: _jakarta(
                    size: 12,
                    weight: FontWeight.w600,
                    color: _FColors.forest,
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

/// Shopping bag icon with the live cart count badge.
class _CartAction extends StatelessWidget {
  const _CartAction();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: BuyerNavCounts.cart,
      builder: (context, count, _) {
        final badge = count > 99 ? '99+' : '$count';
        return Semantics(
          button: true,
          label: count > 0 ? 'Cart, $count' : 'Cart',
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                IconButton(
                  tooltip: 'Cart',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MockupCartScreen(),
                    ),
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.shopping_bag_outlined,
                    size: 22,
                    color: _FColors.forest,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: 5,
                    right: 3,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 15),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: _FColors.red,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: Colors.white, width: 1),
                      ),
                      child: Text(
                        badge,
                        textAlign: TextAlign.center,
                        style: _jakarta(
                          size: 8.5,
                          weight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
