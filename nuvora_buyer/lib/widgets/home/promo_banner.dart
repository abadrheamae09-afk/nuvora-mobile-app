// ============================================================
// promo_banner.dart
// Gradient promo carousel with pill tag, headline, subtitle,
// "Shop Now" pill and dots.
//
// The Shop Now button and the banner keep the same destination
// the old banner used (the featured product list). Copy is the
// design reference's promo copy — layout only, no data.
//
// Height follows the content (scaled text + dots space), so the
// card never overflows on narrow phones or large font sizes.
// ============================================================

import 'package:flutter/material.dart';

import 'home_theme.dart';

class PromoBanner extends StatefulWidget {
  const PromoBanner({super.key, required this.onShopNow});

  final VoidCallback onShopNow;

  @override
  State<PromoBanner> createState() => _PromoBannerState();
}

class _PromoBannerState extends State<PromoBanner> {
  final PageController _controller = PageController();
  final ValueNotifier<int> _index = ValueNotifier<int>(0);

  static const List<Map<String, String>> _banners = [
    {
      'tag': 'SUPER SALE 11.11',
      'title': 'Up to 80% OFF\nCurated Finds',
      'subtitle': 'Claim ₱500 off vouchers & free shipping',
    },
    {
      'tag': 'FREE SHIPPING',
      'title': 'Zero Delivery\nFees Today',
      'subtitle': 'No minimum spend, nationwide',
    },
    {
      'tag': 'CURATED PICKS',
      'title': 'Handpicked\nFor You',
      'subtitle': 'Fresh finds from trusted sellers',
    },
  ];

  @override
  void dispose() {
    _controller.dispose();
    _index.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The card grows with the phone's text size instead of clipping.
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1).clamp(1.0, 2.0);

    // Minimum base height that fits the content at 1x text, plus a
    // proportional allowance for larger system fonts (clamped at 2x
    // below so the measured height always covers the rendered text).
    final bannerHeight = 200.0 + (textScale - 1.0) * 150.0;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SizedBox(
        height: bannerHeight,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 2.0,
          child: PageView.builder(
            controller: _controller,
            itemCount: _banners.length,
            onPageChanged: (i) => _index.value = i,
            itemBuilder: (context, i) => _BannerSlide(
              tag: _banners[i]['tag']!,
              title: _banners[i]['title']!,
              subtitle: _banners[i]['subtitle']!,
              activeDot: _index,
              onShopNow: widget.onShopNow,
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerSlide extends StatelessWidget {
  const _BannerSlide({
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.activeDot,
    required this.onShopNow,
  });

  final String tag;
  final String title;
  final String subtitle;
  final ValueNotifier<int> activeDot;
  final VoidCallback onShopNow;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            HomeColors.bannerStart,
            HomeColors.bannerMid,
            HomeColors.bannerEnd,
          ],
        ),
        boxShadow: const [
          BoxShadow(
            color: HomeColors.shadow,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Decorative translucent circles.
          Positioned(
            top: -34,
            right: -18,
            child: Container(
              width: 132,
              height: 132,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x14FFFFFF),
              ),
            ),
          ),
          Positioned(
            right: 26,
            bottom: -30,
            child: Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x0FFFFFFF),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x26FFFFFF),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0x33FFFFFF)),
                  ),
                  child: Text(
                    tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: homeJakarta(
                      size: 10,
                      weight: FontWeight.w800,
                      color: HomeColors.emeraldLight,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: homePlayfair(
                      size: 24,
                      weight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Flexible(
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: homeJakarta(
                      size: 12,
                      color: HomeColors.emeraldLight,
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: onShopNow,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: HomeColors.linen,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Shop Now',
                          maxLines: 1,
                          style: homeJakarta(
                            size: 12,
                            weight: FontWeight.w700,
                            color: HomeColors.forest,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: HomeColors.forest,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 9,
            child: ValueListenableBuilder<int>(
              valueListenable: activeDot,
              builder: (context, active, _) => Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var d = 0; d < 3; d++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: d == active ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: d == active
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
  }
}
