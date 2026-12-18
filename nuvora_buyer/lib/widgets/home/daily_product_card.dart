// ============================================================
// daily_product_card.dart
// Daily Discover grid card.
//
// Real data only: image, name, price, old price, discount,
// rating/review count and sold count all come from the catalogue
// endpoints. The card hides any badge whose field is missing
// (e.g. no mall/store tier or shipping flag exists in the card
// payload) instead of inventing one.
//
// Every interaction is the home screen's existing one: tap opens
// the product, tap the store name opens the store, the heart
// toggles the same wishlist, the cart button adds to the same cart.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/widgets/buyer_product_image.dart';
import 'home_theme.dart';

class DailyProductCard extends StatefulWidget {
  const DailyProductCard({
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
  State<DailyProductCard> createState() => _DailyProductCardState();
}

class _DailyProductCardState extends State<DailyProductCard> {
  bool _liking = false;
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final name = product['name']?.toString() ?? 'Product';
    final image = product['image'];
    final price = product['price'];
    final oldPrice = product['old_price'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;
    final rating = (product['rating'] as num?)?.toDouble() ?? 0;
    final reviews = (product['review_count'] as num?)?.toInt() ?? 0;
    final soldRaw = product['sold_count'] ?? product['sold'];
    final sold = soldRaw is num ? soldRaw.toInt() : 0;
    final soldOut = product['in_stock'] == false || stock <= 0;
    final store = product['store'];
    final storeName = store is Map
        ? (store['name'] ?? '').toString().trim()
        : '';

    return GestureDetector(
      onTap: widget.onOpen,
      behavior: HitTestBehavior.opaque,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: HomeColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: HomeColors.hairline),
          boxShadow: const [
            BoxShadow(
              color: HomeColors.shadow,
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
                      color: HomeColors.imageBg,
                      child: BuyerProductImage(
                        url: image,
                        label: name,
                        iconSize: 36,
                        backgroundColor: HomeColors.imageBg,
                        placeholderColor: HomeColors.hairline,
                      ),
                    ),
                  ),
                  if (soldOut)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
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
                          color: HomeColors.amber,
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(4),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$discount%',
                              style: homeJakarta(
                                size: 9,
                                weight: FontWeight.w800,
                                color: HomeColors.stone900,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              'OFF',
                              style: homeJakarta(
                                size: 7,
                                weight: FontWeight.w800,
                                color: HomeColors.stone900,
                                height: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: _liking
                          ? null
                          : () async {
                              setState(() => _liking = true);
                              await widget.onToggleWishlist();
                              if (mounted) setState(() => _liking = false);
                            },
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x2E163826),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          widget.liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 15,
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
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: homeJakarta(
                        size: 12,
                        weight: FontWeight.w500,
                        height: 1.25,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Flexible(
                                    child: Text(
                                      price is num ? homeMoney(price) : '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: homeJakarta(
                                        size: 12,
                                        weight: FontWeight.w800,
                                        color: HomeColors.red,
                                      ),
                                    ),
                                  ),
                                  if (oldPrice is num &&
                                      price is num &&
                                      oldPrice > price) ...[
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        homeMoney(oldPrice),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            homeJakarta(
                                              size: 10,
                                              color: HomeColors.muted,
                                            ).copyWith(
                                              decoration:
                                                  TextDecoration.lineThrough,
                                            ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: soldOut || _adding
                                  ? null
                                  : () async {
                                      setState(() => _adding = true);
                                      await widget.onAdd();
                                      if (mounted) {
                                        setState(() => _adding = false);
                                      }
                                    },
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: soldOut
                                      ? HomeColors.imageBg
                                      : HomeColors.forest,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.add_shopping_cart_rounded,
                                  size: 13,
                                  color: soldOut
                                      ? HomeColors.muted
                                      : Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (rating > 0) ...[
                              const Icon(
                                Icons.star_rounded,
                                size: 11,
                                color: HomeColors.star,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                rating.toStringAsFixed(1),
                                style: homeJakarta(
                                  size: 10,
                                  weight: FontWeight.w600,
                                  color: HomeColors.ink,
                                ),
                              ),
                              if (reviews > 0)
                                Text(
                                  ' (${homeCompactCount(reviews)})',
                                  style: homeJakarta(
                                    size: 10,
                                    color: HomeColors.muted,
                                  ),
                                ),
                            ],
                            const Spacer(),
                            if (sold > 0)
                              Flexible(
                                child: Text(
                                  '${homeCompactCount(sold)} sold',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: homeJakarta(
                                    size: 9,
                                    color: HomeColors.muted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (storeName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          GestureDetector(
                            onTap: widget.onOpenStore,
                            behavior: HitTestBehavior.opaque,
                            child: Text(
                              storeName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: homeJakarta(
                                size: 9,
                                weight: FontWeight.w500,
                                color: HomeColors.muted,
                              ),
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

/// Grey placeholder shown while the first catalogue request runs.
class DailyProductSkeleton extends StatelessWidget {
  const DailyProductSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: HomeColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HomeColors.hairline),
      ),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: const BoxDecoration(
                color: HomeColors.imageBg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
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
