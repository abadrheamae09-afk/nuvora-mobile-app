// ============================================================
// live_screen.dart
// NUVORA Live — overview of every seller who is live right now.
//
// This screen is only an overview feed. It has no live room and
// no Buy Now or Add to Cart buttons.
//
// All rooms are hardcoded in a local list. Nothing is fetched
// from an API or database. Thumbnails use reliable Picsum
// placeholders and every image falls back to a soft cream box
// with a sensors icon when it fails to load.
// ============================================================

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/navigation/buyer_nav_bar.dart';
import 'search_results_screen.dart';

class _LColors {
  static const cream = Color(0xFFFBF9F5);
  static const card = Colors.white;
  static const forest = Color(0xFF072417);
  static const red = Color(0xFFBA1A1A);
  static const border = Color(0x1F072417);
  static const ink = Color(0xFF1C1B1B);
  static const muted = Color(0xFF727973);
  static const imageFallback = Color(0xFFEFEEEA);
}

TextStyle _jakarta({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _LColors.ink,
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
  Color color = _LColors.forest,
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

/// Viewer count shortened to K above 999 (for example 1400 → 1.4K).
String _formatViewers(int viewers) {
  if (viewers < 1000) return '$viewers';
  final thousands = viewers / 1000;
  if (thousands >= 10) return '${thousands.round()}K';
  final text = thousands.toStringAsFixed(1);
  if (text.endsWith('.0')) {
    return '${text.substring(0, text.length - 2)}K';
  }
  return '${text}K';
}

/// One live room. Every field is hardcoded in [_liveRooms].
class _LiveRoom {
  const _LiveRoom({
    required this.store,
    required this.title,
    required this.viewers,
    required this.pinnedProduct,
    required this.pinnedPrice,
    required this.category,
    required this.seed,
    this.followed = false,
  });

  final String store;
  final String title;
  final int viewers;
  final String pinnedProduct;
  final double pinnedPrice;
  final String category;
  final String seed;
  final bool followed;

  String get thumbnailUrl => 'https://picsum.photos/seed/$seed-live/400/530';
  String get avatarUrl => 'https://picsum.photos/seed/$seed-avatar/120/120';
  String get productImageUrl => 'https://picsum.photos/seed/$seed-product/160/160';
}

/// Local live room list. No API or database is used.
const List<_LiveRoom> _liveRooms = [
  _LiveRoom(
    store: 'RIA Clothing Store',
    title: 'Midday Atelier: Linen & Flounced Tops Try-On',
    viewers: 1400,
    pinnedProduct: 'RIA Pinstripe Flounced Top',
    pinnedPrice: 499.0,
    category: 'fashion',
    seed: 'ria-clothing-store',
    followed: true,
  ),
  _LiveRoom(
    store: 'Terra Studio',
    title: 'Hand-Thrown Stoneware & Matcha Sets',
    viewers: 620,
    pinnedProduct: 'Stoneware Matcha Bowl Set',
    pinnedPrice: 850.0,
    category: 'home',
    seed: 'terra-studio',
  ),
  _LiveRoom(
    store: 'Verdant Skin',
    title: 'Botanical Glow Routine & Q&A',
    viewers: 890,
    pinnedProduct: 'Botanical Glow Serum',
    pinnedPrice: 1250.0,
    category: 'beauty',
    seed: 'verdant-skin',
    followed: true,
  ),
  _LiveRoom(
    store: 'Sola Atelier',
    title: 'Weekend Resort: Woven Totes',
    viewers: 415,
    pinnedProduct: 'Handwoven Resort Tote',
    pinnedPrice: 1680.0,
    category: 'fashion',
    seed: 'sola-atelier',
  ),
  _LiveRoom(
    store: 'Maison Linen',
    title: 'Organic Bedding & Scented Candles',
    viewers: 310,
    pinnedProduct: 'Organic Linen Sheet Set',
    pinnedPrice: 690.0,
    category: 'home',
    seed: 'maison-linen',
    followed: true,
  ),
  _LiveRoom(
    store: 'Lune Atelier',
    title: 'Silk Scarves & Parisian Layering',
    viewers: 780,
    pinnedProduct: 'Printed Silk Scarf',
    pinnedPrice: 590.0,
    category: 'fashion',
    seed: 'lune-atelier',
  ),
  _LiveRoom(
    store: 'Bloom Room',
    title: 'Everyday Makeup Bag Edit',
    viewers: 1200,
    pinnedProduct: 'Velvet Blush Duo',
    pinnedPrice: 420.0,
    category: 'beauty',
    seed: 'bloom-room',
  ),
  _LiveRoom(
    store: 'Oak & Ember',
    title: 'Cozy Corner: Throws & Ceramic Lamps',
    viewers: 540,
    pinnedProduct: 'Handmade Ceramic Lamp',
    pinnedPrice: 1450.0,
    category: 'home',
    seed: 'oak-and-ember',
  ),
  _LiveRoom(
    store: 'Aster Threads',
    title: 'Linen Shirts for Warm Days',
    viewers: 350,
    pinnedProduct: 'Relaxed Linen Shirt',
    pinnedPrice: 720.0,
    category: 'fashion',
    seed: 'aster-threads',
  ),
  _LiveRoom(
    store: 'Dew Botanics',
    title: 'Evening Skincare: Toners & Mists',
    viewers: 660,
    pinnedProduct: 'Hydrating Rose Mist',
    pinnedPrice: 380.0,
    category: 'beauty',
    seed: 'dew-botanics',
  ),
  _LiveRoom(
    store: 'Hearth & Home',
    title: 'Weekend Hosting: Table Linens',
    viewers: 290,
    pinnedProduct: 'Washed Linen Table Runner',
    pinnedPrice: 520.0,
    category: 'home',
    seed: 'hearth-and-home',
  ),
  _LiveRoom(
    store: 'Fable Knits',
    title: 'Soft Knitwear Restock',
    viewers: 480,
    pinnedProduct: 'Cloud Ribbed Cardigan',
    pinnedPrice: 890.0,
    category: 'fashion',
    seed: 'fable-knits',
  ),
];

const List<String> _filters = [
  'For You',
  'Following',
  'Fashion',
  'Beauty',
  'Home & Living',
];

class MockupLiveScreen extends StatefulWidget {
  const MockupLiveScreen({super.key, this.showNavBar = true});

  /// False when hosted by [BuyerTabShell], which owns the bottom bar.
  final bool showNavBar;

  @override
  State<MockupLiveScreen> createState() => _MockupLiveScreenState();
}

class _MockupLiveScreenState extends State<MockupLiveScreen>
    with SingleTickerProviderStateMixin {
  final math.Random _random = math.Random();
  late final List<int> _viewers;
  int _filterIndex = 0;

  Timer? _viewerTimer;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _viewers = [for (final room in _liveRooms) room.viewers];
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _scheduleViewerTick();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _pulse.stop();
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _viewerTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  /// Small random up/down viewer changes every 3 to 5 seconds.
  void _scheduleViewerTick() {
    _viewerTimer = Timer(Duration(seconds: 3 + _random.nextInt(3)), () {
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _viewers.length; i++) {
          final step = math.max(3, (_viewers[i] * 0.015).round());
          final delta = _random.nextInt(step * 2 + 1) - step;
          final next = _viewers[i] + delta;
          _viewers[i] = next < 1 ? 1 : next;
        }
      });
      _scheduleViewerTick();
    });
  }

  bool _matchesFilter(_LiveRoom room, String filter) {
    switch (filter) {
      case 'For You':
        return true;
      case 'Following':
        return room.followed;
      case 'Fashion':
        return room.category == 'fashion';
      case 'Beauty':
        return room.category == 'beauty';
      case 'Home & Living':
        return room.category == 'home';
      default:
        return true;
    }
  }

  void _openLiveRoom(_LiveRoom room) {
    // The live room page is not built yet. The card shows its pressed state.
  }

  @override
  Widget build(BuildContext context) {
    final filter = _filters[_filterIndex];
    final shown = <int>[
      for (var i = 0; i < _liveRooms.length; i++)
        if (_matchesFilter(_liveRooms[i], filter)) i,
    ];

    return Scaffold(
      backgroundColor: _LColors.cream,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: CustomScrollView(
            slivers: [
              _buildHeader(),
              SliverToBoxAdapter(child: _buildFilterPills()),
              SliverToBoxAdapter(child: _buildTitleRow(shown.length)),
              if (shown.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      16,
                      32,
                      16,
                      kBuyerNavBottomPadding,
                    ),
                    child: Text(
                      'No live rooms here right now.',
                      textAlign: TextAlign.center,
                      style: _jakarta(size: 12, color: _LColors.muted),
                    ),
                  ),
                )
              else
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
                    childCount: shown.length,
                    itemBuilder: (_, index) {
                      final roomIndex = shown[index];
                      final room = _liveRooms[roomIndex];
                      return _LiveRoomCard(
                        room: room,
                        viewers: _viewers[roomIndex],
                        pulse: _pulse,
                        onTap: () => _openLiveRoom(room),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: widget.showNavBar
          ? const BuyerNavBar(current: BuyerTab.live)
          : null,
    );
  }

  // ── Sticky header ─────────────────────────────────────────
  Widget _buildHeader() {
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      backgroundColor: _LColors.cream,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: const Color(0x1F072417),
      foregroundColor: _LColors.forest,
      titleSpacing: 12,
      centerTitle: false,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.sensors_rounded,
            size: 20,
            color: _LColors.forest,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'NUVORA Live',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _playfair(size: 18, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Search',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const MockupSearchResultsScreen(),
            ),
          ),
          icon: const Icon(
            Icons.search_rounded,
            size: 22,
            color: _LColors.forest,
          ),
        ),
        const _LiveCartButton(),
        const SizedBox(width: 4),
      ],
    );
  }

  // ── Category pills ────────────────────────────────────────
  Widget _buildFilterPills() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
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
          color: active ? _LColors.forest : _LColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? _LColors.forest : _LColors.border,
          ),
        ),
        child: Text(
          _filters[index],
          maxLines: 1,
          style: _jakarta(
            size: 11,
            weight: FontWeight.w600,
            color: active ? Colors.white : _LColors.muted,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  // ── Title row: Happening Now + live room count ────────────
  Widget _buildTitleRow(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              'Happening Now',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _playfair(size: 18, weight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count ${count == 1 ? 'live room' : 'live rooms'}',
            maxLines: 1,
            style: _jakarta(
              size: 10.5,
              weight: FontWeight.w600,
              color: _LColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Live room card ──────────────────────────────────────────
class _LiveRoomCard extends StatefulWidget {
  const _LiveRoomCard({
    required this.room,
    required this.viewers,
    required this.pulse,
    required this.onTap,
  });

  final _LiveRoom room;
  final int viewers;
  final Animation<double> pulse;
  final VoidCallback onTap;

  @override
  State<_LiveRoomCard> createState() => _LiveRoomCardState();
}

class _LiveRoomCardState extends State<_LiveRoomCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    return Semantics(
      button: true,
      label: '${room.store}, live: ${room.title}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _LColors.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _LColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F072417),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Thumbnail, styled like a video frame.
                AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _LiveImage(url: room.thumbnailUrl),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Color(0xCC072417),
                            ],
                            stops: [0.55, 1.0],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: _LiveBadge(pulse: widget.pulse),
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: _ViewerPill(viewers: widget.viewers),
                      ),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: _SellerAvatar(
                          url: room.avatarUrl,
                          pulse: widget.pulse,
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
                      Text(
                        room.store.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _jakarta(
                          size: 8,
                          weight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: _LColors.muted,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        room.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _playfair(
                          size: 12,
                          weight: FontWeight.w600,
                          color: _LColors.ink,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(height: 1, color: _LColors.border),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              width: 26,
                              height: 26,
                              child: _LiveImage(
                                url: room.productImageUrl,
                                iconSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _peso(room.pinnedPrice),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _jakarta(
                                size: 12,
                                weight: FontWeight.w800,
                                color: _LColors.forest,
                                height: 1.1,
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
        ),
      ),
    );
  }
}

// ── LIVE badge with animated equalizer bars ─────────────────
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.pulse});

  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: _LColors.red,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (_, _) {
              final t = pulse.value;
              return SizedBox(
                width: 10,
                height: 9,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        width: 2,
                        height: 3 + 6 * _barWave(t, i),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 4),
          Text(
            'LIVE',
            style: _jakarta(
              size: 8,
              weight: FontWeight.w800,
              letterSpacing: 0.5,
              color: Colors.white,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  double _barWave(double t, int index) {
    final phase = t + index * 0.33;
    return 0.5 + 0.5 * math.sin(2 * math.pi * phase);
  }
}

// ── Viewer count pill ───────────────────────────────────────
class _ViewerPill extends StatelessWidget {
  const _ViewerPill({required this.viewers});

  final int viewers;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x99072417),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.visibility_rounded,
            size: 10,
            color: Colors.white,
          ),
          const SizedBox(width: 3),
          Text(
            _formatViewers(viewers),
            style: _jakarta(
              size: 8.5,
              weight: FontWeight.w700,
              color: Colors.white,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Seller avatar with pulsing red live ring ────────────────
class _SellerAvatar extends StatelessWidget {
  const _SellerAvatar({required this.url, required this.pulse});

  final String url;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (_, _) {
              final t = pulse.value;
              final scale = 0.94 + 0.14 * t;
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _LColors.red.withAlpha((90 + 165 * t).round()),
                      width: 2,
                    ),
                  ),
                ),
              );
            },
          ),
          ClipOval(
            child: SizedBox(
              width: 25,
              height: 25,
              child: _LiveImage(url: url, iconSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Image with cream fallback (never an error message) ──────
class _LiveImage extends StatelessWidget {
  const _LiveImage({required this.url, this.iconSize = 24});

  final String url;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return _LiveImageFallback(iconSize: iconSize);
      },
      errorBuilder: (_, _, _) => _LiveImageFallback(iconSize: iconSize),
    );
  }
}

class _LiveImageFallback extends StatelessWidget {
  const _LiveImageFallback({required this.iconSize});

  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _LColors.imageFallback,
      alignment: Alignment.center,
      child: Icon(
        Icons.sensors_rounded,
        size: iconSize,
        color: _LColors.muted,
      ),
    );
  }
}

// ── Cart icon with badge (uses the shared buyer cart count) ─
class _LiveCartButton extends StatelessWidget {
  const _LiveCartButton();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: BuyerNavCounts.cart,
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
                  onPressed: () =>
                      Navigator.of(context).push(buyerCartRoute()),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.shopping_bag_outlined,
                    size: 22,
                    color: _LColors.forest,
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
                        color: _LColors.red,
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
