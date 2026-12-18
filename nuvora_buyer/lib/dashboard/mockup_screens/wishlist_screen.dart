// ============================================================
// wishlist_screen.dart
// Buyer wishlist: saved products with remove and add-to-cart.
// Shows empty state when list is empty.
// Redesigned UI: "Botanical Boutique" (NUVORA) to match the
// buyer login / home / categories screens. Routing/logic is
// unchanged: tapping a tile opens MockupProductDetailsScreen,
// "Start Shopping" pops, bottom-nav taps only set the index.
// ============================================================

import 'package:flutter/material.dart';
import '../../core/api/buyer_api.dart';
import '../../core/data/buyer_guest_wishlist.dart';
import '../../core/media/buyer_images.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_add_to_cart_modal.dart';
import '../../core/widgets/buyer_product_image.dart';
import 'cart_screen.dart';
import 'package:google_fonts/google_fonts.dart';

// ── Design tokens for this screen (from the redesign) ───────
class _WColors {
  static const background = Color(0xFFFCF9F8);
  static const forest = Color(0xFF173628); // primary-container
  static const forestDeep = Color(0xFF012114); // primary
  static const sage = Color(0xFFC2E9C7); // secondary-container
  static const sageText = Color(0xFF2C4E35);
  static const secondary = Color(0xFF44664B);
  static const amber = Color(0xFFE9C176); // tertiary-fixed-dim
  static const amberSoft = Color(0xFFFFDEAD); // tertiary-fixed
  static const amberText = Color(0xFF281900);
  static const amberChipText = Color(0xFF5D4201);
  static const lowSurface = Color(0xFFF6F3F2);
  static const container = Color(0xFFF0EDED);
  static const containerHighest = Color(0xFFE5E2E1);
  static const imageBg = Color(0xFFF8FAF8);
  static const ink = Color(0xFF1C1B1B);
  static const inkSoft = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineSoft = Color(0xFFC1C8C2);
  static const hairline = Color(0x0D173628); // 5% forest
  static const shadow = Color(0x0A173628); // 4% forest
  static const danger = Color(0xFFBA1A1A);
  static const dangerSoft = Color(0xFFFFDAD6);
}

TextStyle _jakarta({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _WColors.ink,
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
  FontWeight weight = FontWeight.w600,
  Color color = _WColors.forestDeep,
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

// Wishlist rows arrive as JSON; the backend can send a number or a numeric
// string, so every figure is read through these instead of a hard cast.
double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}'.trim()) ?? 0;
}

double? _toDoubleOrNull(dynamic value) {
  if (value is num) return value.toDouble();
  final text = '${value ?? ''}'.trim();
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

int? _toIntOrNull(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}'.trim());
}

String _peso(double v) {
  final parts = v.toStringAsFixed(2).split('.');
  final whole = parts[0]
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '₱$whole.${parts[1]}';
}

String _soldShort(int sold) {
  if (sold <= 0) return '';
  if (sold >= 1000) {
    final k = sold / 1000;
    return '${k.toStringAsFixed(1)}k pcs sold';
  }
  return '$sold pcs sold';
}

// How the stock / status chip under the product name looks.
enum _StatusStyle { inStock, fewLeft, neutral }

// How the small badge on the product image looks.
enum _BadgeStyle { light, amber, sale, muted }

class _WishlistItem {
  _WishlistItem({
    this.id = 0,
    this.imageUrl,
    required this.name,
    required this.price,
    required this.color,
    required this.seller,
    required this.icon,
    required this.badge,
    required this.badgeStyle,
    required this.status,
    required this.statusStyle,
    this.extra,
    this.oldPrice,
    this.inStock = true,
    this.sold = 0,
  });

  /// The product id (`/products/{id}`), 0 when the row has no product.
  final int id;

  /// The saved card photo, when the wishlist row has one.
  final String? imageUrl;

  final String name;
  final double price;
  final Color color;
  final String seller;
  final IconData icon;
  final String badge;
  final _BadgeStyle badgeStyle;
  final String status;
  final _StatusStyle statusStyle;
  final String? extra;
  final double? oldPrice;
  final bool inStock;
  final int sold;

  bool get onSale => oldPrice != null;
}

enum _Filter { all, inStock, onSale }

class MockupWishlistScreen extends StatefulWidget {
  const MockupWishlistScreen({super.key, this.showNavBar = true});

  /// False when hosted by [BuyerTabShell].
  final bool showNavBar;

  @override
  State<MockupWishlistScreen> createState() => _MockupWishlistScreenState();
}

class _MockupWishlistScreenState extends State<MockupWishlistScreen> {

  _Filter _filter = _Filter.all; // view-only filter
  bool _showBanner = true; // design-only banner dismiss

  /// The signed-in buyer's real wishlist (the website's `wishlists` rows).
  List<_WishlistItem> _items = <_WishlistItem>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadWishlist();
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                error
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: _jakarta(color: Colors.white, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: error ? _WColors.danger : _WColors.forest,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _openCart() {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MockupCartScreen()),
    );
  }

  Future<void> _loadWishlist() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      // Signed in: the website's own `wishlists` rows. Signed out: the ids
      // saved on this device, with every price and photo read live from the
      // catalogue (the same way the guest cart is rendered).
      final signedIn = await BuyerApi.instance.hasSession();
      final rows = signedIn
          ? await BuyerApi.instance.liveWishlistItems()
          : <Map<String, dynamic>>[
              for (final id in await BuyerGuestWishlist.items())
                await _guestWishlistRow(id),
            ];

      const palette = [
        Color(0xFF16A34A),
        Color(0xFFEC4899),
        Color(0xFFA855F7),
        Color(0xFFF59E0B),
        Color(0xFF2563EB),
      ];
      const icons = [
        Icons.local_florist_outlined,
        Icons.checkroom_outlined,
        Icons.shopping_bag_outlined,
        Icons.inventory_2_outlined,
      ];

      final items = <_WishlistItem>[];
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final id = _toIntOrNull(row['product_id']) ?? 0;
        if (id <= 0) continue;

        final price = _toDouble(row['price']);
        final old = _toDoubleOrNull(row['old_price']);
        final hasDrop = old != null && old > price;
        final discount = hasDrop ? ((old - price) / old * 100).round() : 0;
        final brand = (row['brand'] ?? '').toString().trim();
        final stock = _toIntOrNull(row['stock']);
        final available =
            row['available'] != false && (stock == null || stock > 0);

        items.add(_WishlistItem(
          id: id,
          // One shared URL builder for every buyer screen: absolute or
          // relative, saved on an old host, or wrapped in an images list.
          imageUrl: BuyerImages.forProduct(row),
          name: (row['name'] ?? 'Product').toString(),
          price: price,
          oldPrice: hasDrop ? old : null,
          color: palette[i % palette.length],
          seller: brand.isEmpty ? 'NUVORA Store' : brand,
          icon: icons[i % icons.length],
          badge: discount > 0 ? '-$discount% OFF' : 'SAVED',
          badgeStyle:
              discount > 0 ? _BadgeStyle.sale : _BadgeStyle.light,
          status: !available
              ? 'Out of stock'
              : (discount > 0 ? 'Price dropped' : 'Saved for later'),
          statusStyle:
              !available ? _StatusStyle.neutral : _StatusStyle.inStock,
          inStock: available,
          sold: _toIntOrNull(row['sold_count']) ?? _toIntOrNull(row['sold']) ?? 0,
        ));
      }

      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.statusCode == 401
            ? 'Please sign in to see your wishlist.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load your wishlist. Check your connection.';
      });
    }
  }

  /// A wishlist card built from the live product, for a guest id.
  Future<Map<String, dynamic>> _guestWishlistRow(int productId) async {
    try {
      final data = await BuyerApi.instance.productDetail(productId);
      final product = data['product'] is Map
          ? Map<String, dynamic>.from(data['product'] as Map)
          : <String, dynamic>{};
      final store = product['store'] is Map
          ? Map<String, dynamic>.from(product['store'] as Map)
          : <String, dynamic>{};
      final images = product['images'];
      final image = images is List && images.isNotEmpty && images.first is Map
          ? (images.first as Map)['url']
          : product['image'];

      return {
        'product_id': productId,
        'name': (product['name'] ?? 'Product').toString(),
        'brand': (store['name'] ?? product['brand'] ?? '').toString(),
        'price': _toDouble(product['price']),
        'old_price': _toDoubleOrNull(product['compare_at_price']),
        'image': image,
        'stock': _toIntOrNull(product['stock']) ?? 0,
      };
    } catch (_) {
      // The product was removed or the store stopped selling it. Keep the
      // card visible and removable, exactly like the web wishlist does.
      return {
        'product_id': productId,
        'name': 'Product removed',
        'price': 0,
        'image': null,
        'available': false,
      };
    }
  }

  Future<void> _remove(int index) async {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];

    setState(() => _items.removeAt(index));

    try {
      // Deletes the same row the website's wishlist deletes (or the device
      // copy for a guest) — never a toggle that could add it back.
      await BuyerApi.instance.removeWishlistItem(item.id);
      await BuyerNavCounts.refresh();
    } catch (_) {
      // The card is already gone from this list; the next load re-syncs it.
    }

    _snack('Removed from wishlist');
  }

  Future<void> _clearAll() async {
    if (_items.isEmpty) return;

    final removed = [..._items];
    setState(() => _items.clear());

    try {
      if (await BuyerApi.instance.hasSession()) {
        // The website clears the wishlist one row at a time; do the same so
        // there is no separate endpoint and nothing drifts.
        for (final item in removed) {
          try {
            await BuyerApi.instance.removeWishlistItem(item.id);
          } catch (_) {
            // One failed row does not stop the rest.
          }
        }
      } else {
        await BuyerGuestWishlist.clear();
      }
      await BuyerNavCounts.refresh();
    } catch (_) {
      // The local list is already empty; the next load re-syncs the truth.
    }

    _snack('Wishlist cleared');
  }

  Future<void> _addToCart(int index) async {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];

    try {
      final result = await BuyerApi.instance.addToCart(item.id);
      await BuyerNavCounts.refresh();
      if (!mounted) return;

      // Success feedback is the shared modal — never shown on a failure.
      await BuyerAddToCartModal.show(
        context,
        productName: item.name,
        cartCount: (result['cart_count'] as num?)?.toInt(),
        onViewCart: _openCart,
      );
    } on BuyerApiException catch (error) {
      _snack(
        error.statusCode == 401
            ? 'Please sign in to use your cart.'
            : error.message,
        error: true,
      );
    } catch (_) {
      _snack('Could not add this item to your cart.', error: true);
    }
  }

  Future<void> _addAllToCart() async {
    final inStock = _items.where((e) => e.inStock).toList();
    var added = 0;
    int? cartCount;

    for (final item in inStock) {
      try {
        final result = await BuyerApi.instance.addToCart(item.id);
        cartCount = (result['cart_count'] as num?)?.toInt() ?? cartCount;
        added++;
      } catch (_) {
        // A single failed item does not stop the batch.
      }
    }

    await BuyerNavCounts.refresh();
    if (!mounted) return;

    if (added == 0) {
      _snack('None of these items could be added. Please try again.',
          error: true);
      return;
    }

    await BuyerAddToCartModal.show(
      context,
      productName: added == 1
          ? inStock.first.name
          : '$added in-stock items added to cart',
      cartCount: cartCount,
      onViewCart: _openCart,
    );
  }

  List<_WishlistItem> get _visible {
    switch (_filter) {
      case _Filter.all:
        return _items;
      case _Filter.inStock:
        return _items.where((e) => e.inStock).toList();
      case _Filter.onSale:
        return _items.where((e) => e.onSale).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inStock = _items.where((e) => e.inStock).toList();
    final inStockTotal = inStock.fold<double>(0, (s, e) => s + e.price);

    return Scaffold(
      backgroundColor: _WColors.background,
      // No top bar on this screen by design: the Wishlist keeps only a
      // plain title at the top of the content (with the item count).
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildPageHeader(),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: _WColors.forest),
                    )
                  : _error != null
                      ? _buildErrorState()
                      : _items.isEmpty
                          ? _buildEmptyState()
                          : RefreshIndicator(
                              color: _WColors.forest,
                              onRefresh: _loadWishlist,
                              child: _buildList(),
                            ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (inStock.isNotEmpty)
            _buildBatchStrip(inStock.length, inStockTotal),
          if (widget.showNavBar)
            const BuyerNavBar(current: BuyerTab.wishlist),
        ],
      ),
    );
  }

  // ── Plain page title: Wishlist [n] (no buttons) ───────────
  Widget _buildPageHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Text('Wishlist', style: _playfair(size: 20, letterSpacing: -0.2)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _WColors.sage,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${_items.length}',
                style: _jakarta(
                  size: 11,
                  weight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: _WColors.sageText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Main scrolling list ───────────────────────────────────
  Widget _buildList() {
    final visible = _visible;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, kBuyerNavBottomPadding),
      children: [
        if (_showBanner && _items.any((e) => e.onSale)) ...[
          _buildPriceDropBanner(),
          const SizedBox(height: 16),
        ],
        _buildFilterRow(),
        const SizedBox(height: 12),
        _buildReservedNote(),
        const SizedBox(height: 16),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: Text(
                'No items match this filter.',
                style: _jakarta(size: 13, color: _WColors.inkSoft),
              ),
            ),
          )
        else
          for (final item in visible) ...[
            _buildWishlistTile(_items.indexOf(item)),
            const SizedBox(height: 14),
          ],
        const SizedBox(height: 6),
        _buildSimilarTeaser(),
      ],
    );
  }

  // ── Price-drop notification pill ──────────────────────────
  Widget _buildPriceDropBanner() {
    final drops = _items.where((e) => e.onSale).toList();
    final first = drops.first;
    final saved = first.oldPrice! - first.price;
    final n = drops.length;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _WColors.sage.withAlpha(128),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _WColors.sage.withAlpha(102)),
        boxShadow: const [
          BoxShadow(
            color: _WColors.shadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(top: 2),
            decoration: const BoxDecoration(
              color: _WColors.sage,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.trending_down_rounded,
                size: 17, color: _WColors.secondary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Good news: $n ${n == 1 ? 'item' : 'items'} on your '
                  'wishlist dropped in price!',
                  style: _jakarta(
                    size: 12,
                    weight: FontWeight.w500,
                    color: _WColors.forestDeep,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Save ${_peso(saved)} on ${first.name.split(' ').take(2).join(' ')}',
                  style: _jakarta(
                    size: 11,
                    weight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: _WColors.secondary,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _showBanner = false),
            child: const Padding(
              padding: EdgeInsets.only(top: 2, left: 6),
              child: Icon(Icons.close_rounded,
                  size: 16, color: _WColors.outline),
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter chips + sort pill ──────────────────────────────
  Widget _buildFilterRow() {
    final all = _items.length;
    final stock = _items.where((e) => e.inStock).length;
    final sale = _items.where((e) => e.onSale).length;
    final chips = <MapEntry<_Filter, String>>[
      MapEntry(_Filter.all, 'All Items ($all)'),
      MapEntry(_Filter.inStock, 'In Stock ($stock)'),
      MapEntry(_Filter.onSale, 'On Sale ($sale)'),
    ];
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in chips) ...[
                  GestureDetector(
                    onTap: () => setState(() => _filter = c.key),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: _filter == c.key
                            ? _WColors.forest
                            : _WColors.lowSurface,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        c.value,
                        style: _jakarta(
                          size: 11,
                          weight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: _filter == c.key
                              ? Colors.white
                              : _WColors.forestDeep,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: _WColors.lowSurface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: _WColors.outlineSoft.withAlpha(77)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Sort:',
                  style: _jakarta(size: 11, color: _WColors.inkSoft)),
              const SizedBox(width: 4),
              Text(
                'Recent',
                style: _jakarta(
                  size: 11,
                  weight: FontWeight.w600,
                  color: _WColors.forestDeep,
                ),
              ),
              const Icon(Icons.expand_more_rounded,
                  size: 14, color: _WColors.outline),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.favorite_border_rounded,
                size: 44, color: _WColors.outline),
            const SizedBox(height: 12),
            Text('Could not load your wishlist',
                textAlign: TextAlign.center,
                style: _playfair(size: 18)),
            const SizedBox(height: 6),
            Text(
              _error ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: _jakarta(
                  size: 12, color: _WColors.outline, height: 1.5),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _loadWishlist,
              child: Text('Try again',
                  style: _jakarta(
                      size: 12,
                      weight: FontWeight.w700,
                      color: _WColors.forest)),
            ),
          ],
        ),
      ),
    );
  }

  // ── Reserved-items note ───────────────────────────────────
  // "Clear all" keeps its original behaviour, just restyled.
  Widget _buildReservedNote() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _WColors.lowSurface.withAlpha(178),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _WColors.outlineSoft.withAlpha(51)),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule_rounded,
              size: 16, color: _WColors.secondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Wishlist items reserved for 24h upon price drop notification.',
              style: _jakarta(
                size: 11,
                color: _WColors.inkSoft,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _clearAll,
            child: Text(
              'Clear all',
              style: _jakarta(
                size: 11,
                weight: FontWeight.w700,
                color: _WColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── One wishlist card ─────────────────────────────────────
  Widget _buildWishlistTile(int index) {
    final item = _items[index];

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: _WColors.dangerSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete_outline_rounded,
            color: _WColors.danger),
      ),
      onDismissed: (_) => _remove(_items.indexOf(item)),
      child: GestureDetector(
        onTap: item.id > 0
            ? () => openBuyerProduct(context, item.id,
                from: BuyerTab.wishlist)
            : null,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: item.onSale
                ? Border.all(color: _WColors.sage.withAlpha(153), width: 2)
                : Border.all(color: _WColors.hairline),
            boxShadow: const [
              BoxShadow(
                color: _WColors.shadow,
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image placeholder + badge
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 104,
                  height: 128,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: (item.imageUrl ?? '').isEmpty
                            ? Container(
                                color: _WColors.imageBg,
                                padding: const EdgeInsets.all(8),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: item.color.withAlpha(36),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    item.icon,
                                    size: 40,
                                    color: item.color.withAlpha(200),
                                  ),
                                ),
                              )
                            : BuyerProductImage(
                                url: item.imageUrl,
                                label: item.name,
                                iconSize: 28,
                              ),
                      ),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: _buildImageBadge(item),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              item.seller.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _jakarta(
                                size: 10,
                                weight: FontWeight.w700,
                                letterSpacing: 0.8,
                                color: _WColors.inkSoft,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        // Remove (filled heart disc)
                        GestureDetector(
                          onTap: () => _remove(_items.indexOf(item)),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: const BoxDecoration(
                              color: _WColors.lowSurface,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.favorite_rounded,
                                size: 18, color: _WColors.forestDeep),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _jakarta(
                        size: 14,
                        weight: FontWeight.w500,
                        color: _WColors.forestDeep,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _buildStatusChip(item),
                        if (item.extra != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              item.extra!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _jakarta(
                                size: 10,
                                color: _WColors.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.only(top: 8),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: _WColors.lowSurface),
                        ),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                _peso(item.price),
                                style: _jakarta(
                                  size: 17,
                                  weight: FontWeight.w700,
                                  letterSpacing: -0.17,
                                  color: _WColors.forestDeep,
                                ),
                              ),
                              if (item.oldPrice != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  _peso(item.oldPrice!),
                                  style: _jakarta(
                                    size: 11,
                                    color: _WColors.outline,
                                  ).copyWith(
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (item.sold > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              _soldShort(item.sold),
                              style: _jakarta(
                                size: 9,
                                color: _WColors.outline,
                                height: 1.1,
                              ),
                            ),
                          ],
                          GestureDetector(
                            onTap: () => _addToCart(_items.indexOf(item)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: _WColors.forest,
                                borderRadius: BorderRadius.circular(99),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x1F173628),
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.shopping_cart_outlined,
                                      size: 15, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Move to Cart',
                                    style: _jakarta(
                                      size: 11,
                                      weight: FontWeight.w700,
                                      letterSpacing: 0.4,
                                      color: Colors.white,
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageBadge(_WishlistItem item) {
    Color bg;
    Color fg;
    FontWeight w = FontWeight.w700;
    switch (item.badgeStyle) {
      case _BadgeStyle.light:
        bg = Colors.white.withAlpha(230);
        fg = _WColors.forestDeep;
        w = FontWeight.w600;
        break;
      case _BadgeStyle.amber:
        bg = _WColors.amber.withAlpha(230);
        fg = _WColors.amberText;
        break;
      case _BadgeStyle.sale:
        bg = _WColors.secondary;
        fg = Colors.white;
        break;
      case _BadgeStyle.muted:
        bg = _WColors.containerHighest;
        fg = _WColors.inkSoft;
        w = FontWeight.w600;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        item.badge,
        style: _jakarta(size: 10, weight: w, letterSpacing: 0.6, color: fg),
      ),
    );
  }

  Widget _buildStatusChip(_WishlistItem item) {
    Color bg;
    Color fg;
    bool dot = false;
    switch (item.statusStyle) {
      case _StatusStyle.inStock:
        bg = _WColors.sage.withAlpha(102);
        fg = _WColors.sageText;
        dot = true;
        break;
      case _StatusStyle.fewLeft:
        bg = _WColors.amberSoft.withAlpha(77);
        fg = _WColors.amberChipText;
        break;
      case _StatusStyle.neutral:
        bg = _WColors.container;
        fg = _WColors.inkSoft;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: _WColors.secondary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            item.status,
            style: _jakarta(
              size: 10,
              weight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  // ── "Similar Botanical Finds" teaser ──────────────────────
  Widget _buildSimilarTeaser() {
    return Container(
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: _WColors.outlineSoft.withAlpha(77)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Similar Botanical Finds', style: _playfair(size: 18)),
                const SizedBox(height: 2),
                Text(
                  'Curated based on your saved aesthetics',
                  style: _jakarta(size: 12, color: _WColors.inkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Explore',
                style: _jakarta(
                  size: 11,
                  weight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: _WColors.secondary,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.arrow_forward_rounded,
                  size: 14, color: _WColors.secondary),
            ],
          ),
        ],
      ),
    );
  }

  // ── Floating "Move All to Cart" strip ─────────────────────
  Widget _buildBatchStrip(int count, double total) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _WColors.background.withAlpha(242),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _WColors.forest.withAlpha(26)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26173628),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ready to order?',
                        style: _jakarta(
                          size: 11,
                          weight: FontWeight.w500,
                          letterSpacing: 0.3,
                          color: _WColors.inkSoft,
                        ),
                      ),
                      Text.rich(
                        TextSpan(
                          text: _peso(total),
                          style: _jakarta(
                            size: 15,
                            weight: FontWeight.w700,
                            color: _WColors.forestDeep,
                          ),
                          children: [
                            TextSpan(
                              text: ' ($count in-stock)',
                              style: _jakarta(
                                size: 12,
                                color: _WColors.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: _addAllToCart,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: _WColors.forest,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33173628),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_shopping_cart_rounded,
                        size: 18, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      'Move All to Cart',
                      style: _jakarta(
                        size: 14,
                        weight: FontWeight.w600,
                        letterSpacing: 0.14,
                        color: Colors.white,
                      ),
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

  // ── Empty state ───────────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: _WColors.sage,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.favorite_outline_rounded,
                  size: 44, color: _WColors.forest),
            ),
            const SizedBox(height: 24),
            Text('Your wishlist is empty',
                textAlign: TextAlign.center, style: _playfair(size: 22)),
            const SizedBox(height: 8),
            Text(
              'Save products you love by tapping the heart icon.',
              textAlign: TextAlign.center,
              style: _jakarta(size: 13, color: _WColors.inkSoft, height: 1.5),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: _WColors.forest,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Start Shopping',
                  style: _jakarta(
                    size: 14,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

