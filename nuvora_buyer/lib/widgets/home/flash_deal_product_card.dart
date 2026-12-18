// ============================================================
// flash_deal_product_card.dart
// Product card used by the Flash Deals page's 2-column masonry
// feed. Renders only real product fields (name, image, price,
// old price, discount, stock, sold count). Missing fields hide.
//
// Interactions: tap opens product details, heart toggles the
// wishlist, and Add to Cart calls the page's existing cart action
// then briefly shows "Added!".
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/buyer_product_image.dart';
import 'home_theme.dart';

class FlashDealColors {
  FlashDealColors._();

  static const cream = Color(0xFFFBF9F5);
  static const card = Colors.white;
  static const forest = Color(0xFF072417);
  static const forestSoft = Color(0xFF1E3A2B);
  static const bronze = Color(0xFF7D562D);
  static const bronzeTrack = Color(0xFFEFE6DA);
  static const red = Color(0xFFBA1A1A);
  static const redTrack = Color(0xFFF8DDDA);
  static const border = Color(0x1F072417);
  static const ink = Color(0xFF1C1B1B);
  static const muted = Color(0xFF727973);
  static const imageBg = Color(0xFFF5F3EF);
}

class FlashDealProductCard extends StatefulWidget {
  const FlashDealProductCard({
    super.key,
    required this.product,
    required this.liked,
    required this.endsIn,
    required this.onOpen,
    required this.onToggleWishlist,
    required this.onAdd,
  });

  final Map<String, dynamic> product;
  final bool liked;
  final Duration endsIn;
  final VoidCallback onOpen;
  final Future<void> Function() onToggleWishlist;

  /// Returns true when the item was added to the cart.
  final Future<bool> Function() onAdd;

  @override
  State<FlashDealProductCard> createState() => _FlashDealProductCardState();
}

class _FlashDealProductCardState extends State<FlashDealProductCard> {
  bool _busy = false;
  bool _liking = false;
  bool _added = false;
  Timer? _addedTimer;

  @override
  void dispose() {
    _addedTimer?.cancel();
    super.dispose();
  }

  double _imageRatio(Map<String, dynamic> product) {
    const ratios = [1.0, 4 / 5, 3 / 4];
    final rawId = product['id'];
    final id = rawId is num
        ? rawId.toInt()
        : (product['name']?.toString() ?? '').hashCode;
    return ratios[id.abs() % ratios.length];
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _formatEnds(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    return '${_two(h)}:${_two(m)}:${_two(s)}';
  }

  String _tagFor(Map<String, dynamic> product) {
    final explicit = (product['tag'] ?? product['badge'] ?? '').toString().trim();
    if (explicit.isNotEmpty) return explicit.toUpperCase();
    final mall = product['is_mall'] ?? product['mall'];
    if (mall == true) return 'MALL';
    if (product['is_hot'] == true) return 'STAR+';
    return 'MALL';
  }

  Future<void> _toggleWishlist() async {
    if (_liking) return;
    setState(() => _liking = true);
    await widget.onToggleWishlist();
    if (mounted) setState(() => _liking = false);
  }

  Future<void> _add() async {
    if (_busy || _added) return;
    setState(() => _busy = true);
    final ok = await widget.onAdd();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _added = ok;
    });
    if (ok) {
      _addedTimer?.cancel();
      _addedTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _added = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final name = product['name']?.toString() ?? 'Product';
    final price = product['price'];
    final oldPrice = product['old_price'];
    final image = product['image'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;
    final soldRaw =
        product['sold_count'] ?? product['sold'] ?? product['units_sold'];
    final sold = soldRaw is num ? soldRaw.toInt() : 0;
    final soldOut = product['in_stock'] == false || stock <= 0;
    final hasOld =
        oldPrice is num && price is num && oldPrice > price && oldPrice > 0;

    // Sold progress bar state.
    final total = sold + (stock > 0 ? stock : 0);
    final claimedPct = total > 0 ? ((sold / total) * 100).round() : 0;
    final sellingFast = !soldOut &&
        (product['low_stock'] == true || stock <= 5 || claimedPct >= 85);
    final String barLabel;
    final double barFill;
    final bool barRed;
    if (soldOut) {
      barLabel = 'SOLD OUT';
      barFill = 1;
      barRed = true;
    } else if (sellingFast) {
      barLabel = 'SELLING FAST';
      barFill = claimedPct.clamp(70, 97) / 100;
      barRed = true;
    } else if (sold > 0) {
      final pct = claimedPct < 10 ? 10 : claimedPct.clamp(10, 95);
      barLabel = claimedPct >= 50 ? '$pct% CLAIMED' : '$sold SOLD';
      barFill = pct / 100;
      barRed = false;
    } else {
      barLabel = 'IN STOCK';
      barFill = 0.25;
      barRed = false;
    }

    final tag = _tagFor(product);
    final tagColor = tag == 'STAR+'
        ? FlashDealColors.bronze
        : FlashDealColors.forestSoft;

    final track = barRed ? FlashDealColors.redTrack : FlashDealColors.bronzeTrack;
    final fillColor = barRed ? FlashDealColors.red : FlashDealColors.bronze;
    final labelColor = barFill >= 0.55
        ? Colors.white
        : (barRed ? FlashDealColors.red : FlashDealColors.bronze);

    return GestureDetector(
      onTap: widget.onOpen,
      behavior: HitTestBehavior.opaque,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: FlashDealColors.card,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: FlashDealColors.border),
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
                    color: FlashDealColors.imageBg,
                    child: BuyerProductImage(
                      url: image,
                      label: name,
                      iconSize: 34,
                      backgroundColor: FlashDealColors.imageBg,
                      placeholderColor: HomeColors.hairline,
                    ),
                  ),
                  Positioned(
                    top: 6,
                    left: 6,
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
                              color: Color(0x22072417),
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
                              ? FlashDealColors.red
                              : FlashDealColors.ink,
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
                          color: FlashDealColors.red,
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(4),
                          ),
                        ),
                        child: Text(
                          '-$discount%',
                          maxLines: 1,
                          style: homeJakarta(
                            size: 9.5,
                            weight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tagColor,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        tag,
                        style: homeJakarta(
                          size: 8,
                          weight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: homeJakarta(
                      size: 12,
                      weight: FontWeight.w500,
                      color: FlashDealColors.ink,
                      height: 1.28,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        flex: 3,
                        child: Text(
                          price is num ? homeMoney(price) : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: homeJakarta(
                            size: 14,
                            weight: FontWeight.w800,
                            color: FlashDealColors.bronze,
                            height: 1.1,
                          ),
                        ),
                      ),
                      if (hasOld) ...[
                        const SizedBox(width: 4),
                        Flexible(
                          flex: 2,
                          child: Text(
                            homeMoney(oldPrice),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: homeJakarta(
                              size: 10,
                              color: FlashDealColors.muted,
                              height: 1.1,
                            ).copyWith(decoration: TextDecoration.lineThrough),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: FlashDealColors.cream,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: FlashDealColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 10,
                          color: FlashDealColors.bronze,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            'Ends in ${_formatEnds(widget.endsIn)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: homeJakarta(
                              size: 9.5,
                              weight: FontWeight.w600,
                              color: FlashDealColors.ink,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 16,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: track,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: barFill.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: Container(color: fillColor),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              barLabel,
                              maxLines: 1,
                              style: homeJakarta(
                                size: 8,
                                weight: FontWeight.w800,
                                letterSpacing: 0.3,
                                color: labelColor,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: soldOut || _busy ? null : _add,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: double.infinity,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: soldOut
                            ? FlashDealColors.muted
                            : (_added
                                  ? FlashDealColors.bronze
                                  : FlashDealColors.forest),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            soldOut
                                ? 'Sold Out'
                                : _added
                                ? 'Added!'
                                : 'Add to Cart',
                            maxLines: 1,
                            style: homeJakarta(
                              size: 11,
                              weight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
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

/// White placeholder card shown while the Flash Deals products load.
class FlashDealProductSkeleton extends StatelessWidget {
  const FlashDealProductSkeleton({super.key, this.ratioIndex = 0});

  final int ratioIndex;

  @override
  Widget build(BuildContext context) {
    const ratios = [1.0, 4 / 5, 3 / 4];
    final ratio = ratios[ratioIndex.abs() % ratios.length];
    Widget bar(double height, [double? width]) => Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: FlashDealColors.imageBg,
        borderRadius: BorderRadius.circular(3),
      ),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: FlashDealColors.card,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: FlashDealColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: ratio,
            child: Container(color: FlashDealColors.imageBg),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(9, double.infinity),
                const SizedBox(height: 5),
                bar(9, 80),
                const SizedBox(height: 8),
                bar(12, 70),
                const SizedBox(height: 8),
                bar(14, double.infinity),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
