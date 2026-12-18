// ============================================================
// free_shipping_screen.dart
// NUVORA Free Shipping page — a child of Home (Home stays active
// in the bottom bar).
//
// All products on this page are hardcoded in a local list. Nothing
// is fetched from an API or database. Images use reliable Picsum
// placeholders and every image falls back to a soft cream box with
// a small shopping-bag icon when it fails to load.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/navigation/buyer_nav_bar.dart';
import 'cart_screen.dart';

class _SColors {
  static const cream = Color(0xFFFBF9F5);
  static const card = Colors.white;
  static const forest = Color(0xFF072417);
  static const forestSoft = Color(0xFF1E3A2B);
  static const red = Color(0xFFBA1A1A);
  static const border = Color(0x1F072417);
  static const ink = Color(0xFF1C1B1B);
  static const muted = Color(0xFF727973);
  static const star = Color(0xFFF59E0B);
  static const sage = Color(0xFFC2E9C7);
  static const chipBg = Color(0xFFE7F3EA);
  static const imageFallback = Color(0xFFEFEEEA);
}

TextStyle _jakarta({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _SColors.ink,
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
  Color color = _SColors.forest,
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

String _peso(num value) {
  final fixed = value.toStringAsFixed(2);
  final parts = fixed.split('.');
  final digits = parts.first;
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '₱$buffer.${parts.last}';
}

/// Local product list. Every field is hardcoded here; no API is used.
const List<Map<String, Object>> _products = [
  {
    'id': 1,
    'name': 'RIA Pinstripe Flounced Top',
    'price': 499.0,
    'originalPrice': 499.0,
    'discount': 0,
    'category': 'fashion',
    'store': 'RIA Clothing Store',
    'rating': 4.9,
    'soldCount': 120,
    'noMinSpend': false,
    'image': 'https://picsum.photos/seed/ria-pinstripe-top/400/500',
  },
  {
    'id': 2,
    'name': 'KIRSTIENE French Vintage Cottage Dress',
    'price': 699.0,
    'originalPrice': 699.0,
    'discount': 0,
    'category': 'fashion',
    'store': 'Kirstiene Boutique',
    'rating': 5.0,
    'soldCount': 171,
    'noMinSpend': true,
    'image': 'https://picsum.photos/seed/kirstiene-vintage-dress/400/500',
  },
  {
    'id': 3,
    'name': 'NUVORA Botanical Revitalize Glow Serum',
    'price': 549.0,
    'originalPrice': 549.0,
    'discount': 0,
    'category': 'beauty',
    'store': 'The Ordinary Nuvora',
    'rating': 4.8,
    'soldCount': 85,
    'noMinSpend': false,
    'image': 'https://picsum.photos/seed/nuvora-glow-serum/400/500',
  },
  {
    'id': 4,
    'name': 'Pro Wireless ANC Earbuds',
    'price': 599.0,
    'originalPrice': 599.0,
    'discount': 0,
    'category': 'tech',
    'store': 'Tech Craft Audio',
    'rating': 4.9,
    'soldCount': 92,
    'noMinSpend': false,
    'image': 'https://picsum.photos/seed/pro-anc-earbuds/400/500',
  },
  {
    'id': 5,
    'name': 'Minimalist Ceramic Pour-Over Set',
    'price': 780.0,
    'originalPrice': 780.0,
    'discount': 0,
    'category': 'home',
    'store': 'Atelier Home',
    'rating': 4.9,
    'soldCount': 72,
    'noMinSpend': false,
    'image': 'https://picsum.photos/seed/ceramic-pour-over-set/400/500',
  },
  {
    'id': 6,
    'name': 'Ribbed Knit Cardigan',
    'price': 449.0,
    'originalPrice': 449.0,
    'discount': 0,
    'category': 'fashion',
    'store': 'Studio Knits',
    'rating': 4.7,
    'soldCount': 64,
    'noMinSpend': false,
    'image': 'https://picsum.photos/seed/ribbed-knit-cardigan/400/500',
  },
];

const List<String> _filters = [
  'All Free Shipping',
  'No Min. Spend',
  'Fashion',
  'Beauty',
  'Audio & Tech',
  'Home',
];

const Map<int, double> _imageRatios = {
  1: 0.82,
  2: 0.78,
  3: 0.88,
  4: 0.84,
  5: 0.80,
  6: 0.90,
};

class MockupFreeShippingScreen extends StatefulWidget {
  const MockupFreeShippingScreen({super.key});

  @override
  State<MockupFreeShippingScreen> createState() =>
      _MockupFreeShippingScreenState();
}

class _MockupFreeShippingScreenState extends State<MockupFreeShippingScreen> {
  final ValueNotifier<int> _cartCount = ValueNotifier<int>(0);
  final Set<int> _liked = <int>{};
  int _filterIndex = 0;
  bool _voucherClaimed = false;

  @override
  void dispose() {
    _cartCount.dispose();
    super.dispose();
  }

  bool _matchesFilter(Map<String, Object> product, String filter) {
    switch (filter) {
      case 'All Free Shipping':
        return true;
      case 'No Min. Spend':
        return product['noMinSpend'] == true;
      case 'Fashion':
        return product['category'] == 'fashion';
      case 'Beauty':
        return product['category'] == 'beauty';
      case 'Audio & Tech':
        return product['category'] == 'tech';
      case 'Home':
        return product['category'] == 'home';
      default:
        return true;
    }
  }

  void _quickAdd() {
    _cartCount.value = _cartCount.value + 1;
  }

  void _toggleLike(int id) {
    setState(() {
      if (_liked.contains(id)) {
        _liked.remove(id);
      } else {
        _liked.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filter = _filters[_filterIndex];
    final filtered = _products
        .where((product) => _matchesFilter(product, filter))
        .toList();

    return Scaffold(
      backgroundColor: _SColors.cream,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: CustomScrollView(
            slivers: [
              _buildHeader(),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: _buildVoucherBanner(),
                ),
              ),
              SliverToBoxAdapter(child: _buildFilterPills()),
              SliverToBoxAdapter(child: _buildCountRow(filtered.length)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  8,
                  0,
                  8,
                  kBuyerNavBottomPadding,
                ),
                sliver: SliverMasonryGrid.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childCount: filtered.length,
                  itemBuilder: (_, index) {
                    final product = filtered[index];
                    final id = product['id'] as int;
                    return _FreeShippingProductCard(
                      product: product,
                      imageRatio: _imageRatios[id] ?? 0.84,
                      liked: _liked.contains(id),
                      onToggleLike: () => _toggleLike(id),
                      onAdd: _quickAdd,
                    );
                  },
                ),
              ),
            ],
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
      backgroundColor: _SColors.cream,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: const Color(0x1F072417),
      foregroundColor: _SColors.forest,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded, color: _SColors.forest),
      ),
      centerTitle: true,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_shipping_outlined,
            size: 19,
            color: _SColors.forest,
          ),
          const SizedBox(width: 5),
          Text(
            'Free Shipping',
            maxLines: 1,
            style: _playfair(size: 17, weight: FontWeight.w700),
          ),
        ],
      ),
      actions: [
        _CartBadgeButton(count: _cartCount),
        const SizedBox(width: 4),
      ],
    );
  }

  // ── Voucher banner ────────────────────────────────────────
  Widget _buildVoucherBanner() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: BoxDecoration(
        color: _SColors.forestSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.local_shipping_rounded,
                      size: 11,
                      color: _SColors.sage,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'FREE SHIPPING',
                      style: _jakarta(
                        size: 8.5,
                        weight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: _SColors.sage,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Complimentary Delivery',
                  style: _playfair(
                    size: 20,
                    weight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'No Min. Spend • Sitewide & Selected Stores',
                  style: _jakarta(
                    size: 9.5,
                    color: Colors.white.withAlpha(190),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _voucherClaimed = !_voucherClaimed),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: _voucherClaimed ? _SColors.sage : Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                _voucherClaimed ? 'Active' : 'Claim Voucher',
                maxLines: 1,
                style: _jakarta(
                  size: 10.5,
                  weight: FontWeight.w700,
                  color: _SColors.forest,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter pills ──────────────────────────────────────────
  Widget _buildFilterPills() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
      child: Row(
        children: [
          for (var i = 0; i < _filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            _buildPill(i),
          ],
        ],
      ),
    );
  }

  Widget _buildPill(int index) {
    final active = index == _filterIndex;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _filterIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _SColors.forest : _SColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? _SColors.forest : _SColors.border,
          ),
        ),
        child: Text(
          _filters[index],
          maxLines: 1,
          style: _jakarta(
            size: 11,
            weight: FontWeight.w600,
            color: active ? Colors.white : _SColors.muted,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  // ── Item count + sort row ─────────────────────────────────
  Widget _buildCountRow(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count Free Shipping ${count == 1 ? 'Item' : 'Items'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _jakarta(
                size: 10,
                weight: FontWeight.w600,
                color: _SColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Sort: Popular',
                style: _jakarta(
                  size: 10,
                  weight: FontWeight.w600,
                  color: _SColors.forest,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 14,
                color: _SColors.forest,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Product card ────────────────────────────────────────────
class _FreeShippingProductCard extends StatelessWidget {
  const _FreeShippingProductCard({
    required this.product,
    required this.imageRatio,
    required this.liked,
    required this.onToggleLike,
    required this.onAdd,
  });

  final Map<String, Object> product;
  final double imageRatio;
  final bool liked;
  final VoidCallback onToggleLike;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final name = product['name'] as String;
    final store = product['store'] as String;
    final price = product['price'] as num;
    final rating = product['rating'] as num;
    final sold = product['soldCount'] as int;
    final image = product['image'] as String;
    final noMinSpend = product['noMinSpend'] == true;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _SColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _SColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: imageRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _ProductImage(url: image),
                if (noMinSpend)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(235),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'No Min. Spend',
                        style: _jakarta(
                          size: 8,
                          weight: FontWeight.w700,
                          color: _SColors.forest,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggleLike,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x22072417),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 14,
                        color: liked ? _SColors.red : _SColors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _SColors.chipBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_shipping_outlined,
                        size: 10,
                        color: _SColors.forest,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          'Free Shipping',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _jakarta(
                            size: 8.5,
                            weight: FontWeight.w700,
                            color: _SColors.forest,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  store.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _jakarta(
                    size: 8,
                    weight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: _SColors.muted,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _playfair(
                    size: 12,
                    weight: FontWeight.w600,
                    color: _SColors.ink,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 12,
                      color: _SColors.star,
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        '${rating.toStringAsFixed(1)} • $sold sold',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _jakarta(
                          size: 9,
                          color: _SColors.muted,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        _peso(price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _jakarta(
                          size: 13,
                          weight: FontWeight.w800,
                          color: _SColors.forest,
                          height: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Semantics(
                      button: true,
                      label: 'Add $name to cart',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onAdd,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: _SColors.forest,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.shopping_bag_outlined,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Image with cream fallback ───────────────────────────────
class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const _ImageFallback();
      },
      errorBuilder: (_, _, _) => const _ImageFallback(),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _SColors.imageFallback,
      alignment: Alignment.center,
      child: const Icon(
        Icons.shopping_bag_outlined,
        size: 24,
        color: _SColors.muted,
      ),
    );
  }
}

// ── Cart icon with live badge ───────────────────────────────
class _CartBadgeButton extends StatelessWidget {
  const _CartBadgeButton({required this.count});

  final ValueNotifier<int> count;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: count,
      builder: (context, value, _) {
        final badge = value > 99 ? '99+' : '$value';
        return Semantics(
          button: true,
          label: value > 0 ? 'Cart, $value' : 'Cart',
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
                    color: _SColors.forest,
                  ),
                ),
                if (value > 0)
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
                        color: _SColors.red,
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
