// ============================================================
// cart_fly_animation.dart
//
// "Fly to cart" overlay animation for the buyer mobile app.
//
// HOW IT WORKS
// ─────────────
// 1. Call CartFlyAnimation.fly(context, sourceKey, imageUrl)
//    AFTER a successful addToCart API call.
// 2. The service reads the screen-space rect of the source widget
//    (sourceKey), reads the rect of the cart icon via
//    CartFlyAnimation.cartKey, and animates a circular thumbnail
//    from source to cart along a curved Bézier path.
// 3. On landing: BuyerNavCounts.cart badge pops via a separate
//    ScaleTransition driven from CartFlyAnimation.badgePop().
//
// RULES
// ──────
// • Max 3 concurrent flights (excess calls only pulse the badge).
// • Respects AccessibilityFeatures.reduceMotion — if true, skip
//   flight and pulse the badge only.
// • No existing logic is changed.  This file is new.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Attach CartFlyAnimation.cartKey to the cart icon widget so the
/// animation knows where to fly to.
class CartFlyAnimation {
  CartFlyAnimation._();

  // ── The cart icon must have this key attached ──────────────
  static final GlobalKey cartKey = GlobalKey(debugLabel: 'cartFlyTarget');

  // ── Badge pop notifier — listened by the cart badge widget ─
  static final ValueNotifier<int> _popTick = ValueNotifier<int>(0);
  static ValueNotifier<int> get popTick => _popTick;

  static int _activeFlights = 0;
  static const int _maxFlights = 3;

  /// Call this after a successful add-to-cart.
  /// [sourceKey] — GlobalKey on the product image widget.
  /// [imageUrl]  — URL string (may be empty; falls back to green circle).
  static void fly({
    required BuildContext context,
    required GlobalKey sourceKey,
    required String imageUrl,
  }) {
    // Reduce-motion: badge pulse only
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulseBadge();
      return;
    }

    // Too many flights already
    if (_activeFlights >= _maxFlights) {
      _pulseBadge();
      return;
    }

    // Find source rect
    final srcBox =
        sourceKey.currentContext?.findRenderObject() as RenderBox?;
    if (srcBox == null || !srcBox.attached) {
      _pulseBadge();
      return;
    }
    final srcRect =
        srcBox.localToGlobal(Offset.zero) & srcBox.size;

    // Find cart rect
    final cartBox =
        cartKey.currentContext?.findRenderObject() as RenderBox?;
    if (cartBox == null || !cartBox.attached) {
      // Cart not visible — pulse + snackbar handled by caller
      _pulseBadge();
      return;
    }
    final cartRect =
        cartBox.localToGlobal(Offset.zero) & cartBox.size;

    _activeFlights++;

    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;

    entry = OverlayEntry(
      builder: (_) => _FlyingThumb(
        srcRect: srcRect,
        dstRect: cartRect,
        imageUrl: imageUrl,
        onDone: () {
          entry.remove();
          _activeFlights = (_activeFlights - 1).clamp(0, _maxFlights);
          _pulseBadge();
        },
      ),
    );

    overlay.insert(entry);
  }

  static void _pulseBadge() {
    _popTick.value++;
  }
}

// ─────────────────────────────────────────────────────────────
// Internal flying thumbnail widget
// ─────────────────────────────────────────────────────────────
class _FlyingThumb extends StatefulWidget {
  const _FlyingThumb({
    required this.srcRect,
    required this.dstRect,
    required this.imageUrl,
    required this.onDone,
  });

  final Rect srcRect;
  final Rect dstRect;
  final String imageUrl;
  final VoidCallback onDone;

  @override
  State<_FlyingThumb> createState() => _FlyingThumbState();
}

class _FlyingThumbState extends State<_FlyingThumb>
    with SingleTickerProviderStateMixin {
  static const double _thumbSize = 56.0;
  static const Duration _duration = Duration(milliseconds: 700);

  late final AnimationController _ctrl;
  late final Animation<double> _curve;

  // Announce "added to cart" for screen readers once
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: _duration);
    _curve = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeInOutCubic,
    );

    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDone();
      }
    });

    _ctrl.forward();

    // Accessibility announcement, after the first frame so the view exists.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SemanticsService.sendAnnouncement(
        View.of(context),
        'Added to cart',
        TextDirection.ltr,
      );
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Offset _quadBezier(double t, Offset p0, Offset p1, Offset p2) {
    final mt = 1.0 - t;
    return p0 * (mt * mt) + p1 * (2 * mt * t) + p2 * (t * t);
  }

  @override
  Widget build(BuildContext context) {
    final srcCenter = widget.srcRect.center;
    final dstCenter = widget.dstRect.center;

    // Bézier control point: arc upward
    final cp = Offset(
      srcCenter.dx + (dstCenter.dx - srcCenter.dx) * 0.3,
      (srcCenter.dy < dstCenter.dy ? srcCenter.dy : dstCenter.dy) -
          (dstCenter.dy - srcCenter.dy).abs() * 0.4 -
          40,
    );

    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final t = _curve.value;
        final pos = _quadBezier(t, srcCenter, cp, dstCenter);

        // Shrink: 1.0 → 0.35
        final scale = 1.0 - t * 0.65;
        // Fade: full until 70%, then fade out
        final opacity = t < 0.7 ? 1.0 : 1.0 - ((t - 0.7) / 0.3);

        return Positioned(
          left: pos.dx - (_thumbSize / 2) * scale,
          top:  pos.dy - (_thumbSize / 2) * scale,
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
      child: SizedBox(
        width: _thumbSize,
        height: _thumbSize,
        child: ClipOval(
          child: widget.imageUrl.isNotEmpty
              ? Image.network(
                  widget.imageUrl,
                  width: _thumbSize,
                  height: _thumbSize,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _fallback,
                )
              : _fallback,
        ),
      ),
    );
  }

  Widget get _fallback => Container(
        color: const Color(0xFF173628),
        child: const Icon(Icons.shopping_cart_outlined,
            color: Colors.white, size: 28),
      );
}

// ─────────────────────────────────────────────────────────────
// Badge pop widget — wraps the existing badge and bounces it
// whenever CartFlyAnimation._pulseBadge() is called.
// ─────────────────────────────────────────────────────────────
class CartBadgePop extends StatefulWidget {
  const CartBadgePop({super.key, required this.child});
  final Widget child;

  @override
  State<CartBadgePop> createState() => _CartBadgePopState();
}

class _CartBadgePopState extends State<CartBadgePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.7), weight: 40),
      TweenSequenceItem(
        tween: Tween(begin: 1.7, end: 1.0)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 60,
      ),
    ]).animate(_ctrl);

    CartFlyAnimation.popTick.addListener(_onPop);
  }

  void _onPop() {
    if (!mounted) return;
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    CartFlyAnimation.popTick.removeListener(_onPop);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}
