// ============================================================
// masonry_product_card.dart
// Shopee-style card for the 2-column staggered product feed.
//
// Real data only: image, name, price, discount badge, sold count
// and store name come from the same catalogue endpoints the home
// screen already loads. Any field the payload does not contain is
// hidden instead of invented.
//
// Every interaction is the home screen's existing one: tap opens
// the product, the heart toggles the same wishlist, the cart/add
// action calls the same add-to-cart, and the "..." menu exposes
// those same actions plus the store route.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/widgets/buyer_product_image.dart';
import 'home_theme.dart';

class MasonryProductCard extends StatefulWidget {
  const MasonryProductCard({
    super.key,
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
  State<MasonryProductCard> createState() => _MasonryProductCardState();
}

class _MasonryProductCardState extends State<MasonryProductCard> {
  bool _liking = false;
  bool _adding = false;

  /// Varied image ratios (width / height) so the feed staggers like a
  /// waterfall. The ratio is stable per product id.
  double _imageRatio(Map<String, dynamic> product) {
    const ratios = [1.0, 4 / 5, 3 / 4];
    final rawId = product['id'];
    final id = rawId is num
        ? rawId.toInt()
        : (product['name']?.toString() ?? '').hashCode;
    return ratios[id.abs() % ratios.length];
  }

  String _soldLabel(int sold) {
    if (sold >= 10000) {
      return '${sold ~/ 1000}K+ sold';
    }
    if (sold >= 1000) {
      final k = sold / 1000;
      var text = k.toStringAsFixed(1);
      if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
      return '${text}K sold';
    }
    return '$sold sold';
  }

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _adding = true);
    await widget.onAdd();
    if (mounted) setState(() => _adding = false);
  }

  Future<void> _toggleWishlist() async {
    if (_liking) return;
    setState(() => _liking = true);
    await widget.onToggleWishlist();
    if (mounted) setState(() => _liking = false);
  }

  void _openMenu({
    required bool soldOut,
    required String storeName,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.shopping_cart_outlined),
              title: const Text('Add to cart'),
              enabled: !soldOut && !_adding,
              onTap: () {
                Navigator.pop(sheetContext);
                _add();
              },
            ),
            ListTile(
              leading: Icon(
                widget.liked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: widget.liked ? HomeColors.red : null,
              ),
              title: Text(
                widget.liked ? 'Remove from wishlist' : 'Add to wishlist',
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _toggleWishlist();
              },
            ),
            if (storeName.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(storeName),
                subtitle: const Text('Visit store'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  widget.onOpenStore();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final name = product['name']?.toString() ?? 'Product';
    final image = product['image'];
    final price = product['price'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;
    final soldRaw = product['sold_count'] ?? product['sold'];
    final sold = soldRaw is num ? soldRaw.toInt() : 0;
    final hasSold = soldRaw is num && sold > 0;
    final soldOut = product['in_stock'] == false || stock <= 0;
    final store = product['store'];
    final storeName = store is Map
        ? (store['name'] ?? '').toString().trim()
        : '';

    // Real location / delivery fields if the payload ever carries them.
    final deliveryRaw =
        product['delivery_time'] ??
        product['delivery_estimate'] ??
        product['shipping_time'];
    final locationRaw =
        product['location'] ??
        product['seller_location'] ??
        product['store_location'];
    final delivery = deliveryRaw?.toString().trim() ?? '';
    final location = locationRaw?.toString().trim() ?? '';

    return GestureDetector(
      onTap: widget.onOpen,
      behavior: HitTestBehavior.opaque,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: HomeColors.card,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: _imageRatio(product),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: HomeColors.imageBg,
                    child: BuyerProductImage(
                      url: image,
                      label: name,
                      iconSize: 36,
                      backgroundColor: HomeColors.imageBg,
                      placeholderColor: HomeColors.hairline,
                    ),
                  ),
                  if (soldOut)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: HomeColors.stone900,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'SOLD OUT',
                          style: homeJakarta(
                            size: 8,
                            weight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (discount > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        decoration: const BoxDecoration(
                          color: HomeColors.red,
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(4),
                          ),
                        ),
                        child: Text(
                          '-$discount%',
                          maxLines: 1,
                          style: homeJakarta(
                            size: 9,
                            weight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: _liking ? null : _toggleWishlist,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x2E163826),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          widget.liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 14,
                          color: widget.liked
                              ? HomeColors.red
                              : HomeColors.inkSoft,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: homeJakarta(
                      size: 12.5,
                      weight: FontWeight.w500,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          price is num ? homeMoney(price) : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: homeJakarta(
                            size: 13,
                            weight: FontWeight.w800,
                            color: HomeColors.red,
                          ),
                        ),
                      ),
                      if (hasSold) ...[
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _soldLabel(sold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: homeJakarta(
                              size: 9.5,
                              color: HomeColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            if (delivery.isNotEmpty) ...[
                              const Icon(
                                Icons.local_shipping_outlined,
                                size: 11,
                                color: HomeColors.muted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  delivery,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: homeJakarta(
                                    size: 9.5,
                                    color: HomeColors.muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (location.isNotEmpty) ...[
                              const Icon(
                                Icons.location_on_outlined,
                                size: 11,
                                color: HomeColors.muted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  location,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: homeJakarta(
                                    size: 9.5,
                                    color: HomeColors.muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (storeName.isNotEmpty) ...[
                              const Icon(
                                Icons.storefront_outlined,
                                size: 11,
                                color: HomeColors.muted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  storeName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: homeJakarta(
                                    size: 9.5,
                                    color: HomeColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: soldOut || _adding ? null : _add,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.add_shopping_cart_rounded,
                            size: 14,
                            color: soldOut
                                ? HomeColors.muted
                                : HomeColors.forest,
                          ),
                        ),
                      ),
                      const SizedBox(width: 1),
                      GestureDetector(
                        onTap: () => _openMenu(
                          soldOut: soldOut,
                          storeName: storeName,
                        ),
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(2),
                          child: Icon(
                            Icons.more_horiz,
                            size: 15,
                            color: HomeColors.muted,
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
      ),
    );
  }
}

/// Grey placeholder shown while the first catalogue request runs.
class MasonryProductSkeleton extends StatelessWidget {
  const MasonryProductSkeleton({super.key, this.ratioIndex = 0});

  final int ratioIndex;

  @override
  Widget build(BuildContext context) {
    const ratios = [1.0, 4 / 5, 3 / 4];
    final ratio = ratios[ratioIndex.abs() % ratios.length];

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: HomeColors.card,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: ratio,
            child: Container(color: HomeColors.imageBg),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 8, width: 70, color: HomeColors.imageBg),
                const SizedBox(height: 8),
                Container(height: 10, color: HomeColors.imageBg),
                const SizedBox(height: 6),
                Container(height: 10, width: 90, color: HomeColors.imageBg),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
