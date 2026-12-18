// ============================================================
// flash_deals_card.dart
// Flash Deals card: title, live countdown, "See All", and a
// horizontal rail of the real discounted products the home screen
// already loaded.
//
// The countdown is display-only: it ticks to the end of the day.
// Tapping a card opens that product through the same callback (and
// therefore the same route) the home screen always used.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/buyer_product_image.dart';
import 'home_theme.dart';

class FlashDealsCard extends StatelessWidget {
  const FlashDealsCard({
    super.key,
    required this.products,
    required this.onOpenProduct,
    required this.onSeeAll,
  });

  final List<Map<String, dynamic>> products;
  final void Function(Map<String, dynamic> product) onOpenProduct;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.of(
      context,
    ).textScaler.scale(1).clamp(1.0, 2.0);
    const cardWidth = 112.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          color: HomeColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HomeColors.hairlineSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bolt_rounded, size: 18, color: HomeColors.red),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    'FLASH DEALS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: homeJakarta(
                      size: 13,
                      weight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: HomeColors.red,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const _FlashCountdown(),
                const Spacer(),
                GestureDetector(
                  onTap: onSeeAll,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See all',
                        style: homeJakarta(
                          size: 11,
                          weight: FontWeight.w500,
                          color: HomeColors.muted,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: HomeColors.muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: HomeColors.hairlineSoft),
            const SizedBox(height: 10),
            SizedBox(
              height: cardWidth + 60.0 * textScale,
              child: products.isEmpty
                  ? ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 3,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (_, _) =>
                          _FlashDealSkeleton(width: cardWidth),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: products.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => _FlashDealCard(
                        width: cardWidth,
                        product: products[i],
                        onTap: () => onOpenProduct(products[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder tile shown while the first catalogue load is running (or
/// when it failed). Same footprint as a real card so the layout is stable.
class _FlashDealSkeleton extends StatelessWidget {
  const _FlashDealSkeleton({required this.width});

  final double width;

  Widget _bar({required double height, double? barWidth}) => Container(
    width: barWidth,
    height: height,
    decoration: BoxDecoration(
      color: HomeColors.hairlineSoft,
      borderRadius: BorderRadius.circular(6),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: width,
            height: width,
            decoration: BoxDecoration(
              color: HomeColors.imageBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HomeColors.hairlineSoft),
            ),
            child: const Center(
              child: Icon(
                Icons.image_outlined,
                size: 28,
                color: HomeColors.hairline,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _bar(height: 10, barWidth: width * 0.45),
          const SizedBox(height: 6),
          _bar(height: 8, barWidth: width * 0.3),
          const SizedBox(height: 8),
          Container(
            height: 14,
            decoration: BoxDecoration(
              color: HomeColors.orange100,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashDealCard extends StatelessWidget {
  const _FlashDealCard({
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
    final image = product['image'];
    final price = product['price'];
    final oldPrice = product['old_price'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final sold = (product['sold_count'] ?? product['sold']) is num
        ? ((product['sold_count'] ?? product['sold']) as num).toInt()
        : 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;

    final barLabel = stock <= 0
        ? 'SOLD OUT'
        : stock <= 5
        ? 'SELLING FAST'
        : sold > 0
        ? '$sold SOLD'
        : 'IN STOCK';
    final barFill = stock <= 0
        ? 1.0
        : stock <= 5
        ? 0.92
        : stock <= 20
        ? 0.85
        : 0.7;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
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
                color: HomeColors.imageBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: HomeColors.hairlineSoft),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: BuyerProductImage(
                      url: image,
                      label: name,
                      iconSize: 32,
                      backgroundColor: HomeColors.imageBg,
                      placeholderColor: HomeColors.hairline,
                    ),
                  ),
                  if (discount > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: const BoxDecoration(
                          color: HomeColors.amber,
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(8),
                          ),
                        ),
                        child: Text(
                          '-$discount%',
                          style: homeJakarta(
                            size: 10,
                            weight: FontWeight.w800,
                            color: HomeColors.stone900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              price is num ? homeMoney(price) : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: homeJakarta(
                size: 12,
                weight: FontWeight.w800,
                color: HomeColors.red,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              oldPrice is num && price is num && oldPrice > price
                  ? homeMoney(oldPrice)
                  : ' ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: homeJakarta(
                size: 10,
                color: HomeColors.muted,
                height: 1.1,
              ).copyWith(decoration: TextDecoration.lineThrough),
            ),
            const SizedBox(height: 4),
            Container(
              height: 14,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: HomeColors.orange100,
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
                                    HomeColors.hairline,
                                    HomeColors.muted,
                                  ],
                                )
                              : const LinearGradient(
                                  colors: [
                                    HomeColors.orange400,
                                    HomeColors.red,
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    barLabel,
                    maxLines: 1,
                    style: homeJakarta(
                      size: 8,
                      weight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.2,
                      height: 1,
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

/// Counts down to midnight — visual only, no data involved.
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
    // Only this small widget rebuilds each second.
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
      color: HomeColors.stone900,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      text,
      style: homeJakarta(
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
      style: homeJakarta(
        size: 10,
        weight: FontWeight.w700,
        color: HomeColors.stone900,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _box(_two(_left.inHours)),
        _colon(),
        _box(_two(_left.inMinutes.remainder(60))),
        _colon(),
        _box(_two(_left.inSeconds.remainder(60))),
      ],
    );
  }
}
