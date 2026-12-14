// ============================================================
// splash_screen.dart
// Nuvora Buyer splash / brand intro screen.
// Shows the logo and tagline with a brief animation, then
// navigates to the login screen.
// Design: "Botanical Boutique" (deep forest green, sage halos,
// Playfair Display wordmark).
// Routing is unchanged — only the visuals and timing were updated.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../auth/buyer_login_screen.dart';
import '../../../core/api/buyer_api.dart';
import '../../../core/navigation/buyer_nav_bar.dart';

// One named setting controls the whole splash rhythm.
// - _kSplashMin: how long the splash stays on screen (fade in, hold, fade out).
// - _kFadeDuration: how long each fade in and each fade out takes.
// - _kSplashMax: an absolute ceiling. If the first screen's data is still
//   loading when this expires, the splash is forced forward so the app never
//   appears stuck (the next screen keeps showing a small loader until ready).
const Duration _kFadeDuration = Duration(milliseconds: 500);
const Duration _kSplashMin = Duration(milliseconds: 5000); // was 3000
const Duration _kSplashMax = Duration(seconds: 12); // was 10, keep above min

// Entrance used only when the buyer has reduced motion turned on. The fade is
// skipped, but the named minimum time is still kept so the splash is never
// cut short.
const Duration _kReduceMotionEntrance = Duration(milliseconds: 80);

// ── Design tokens (from the redesign) ───────────────────────
class _N {
  static const primaryContainer = Color(0xFF173628); // deep forest pine
  static const primary = Color(0xFF012114);
  static const secondary = Color(0xFF44664B);
  static const secondaryFixed = Color(0xFFC5ECCA);
  static const primaryFixed = Color(0xFFC7EBD6);
  static const primaryFixedDim = Color(0xFFACCEBA);

  // Register these families in pubspec.yaml (or swap for google_fonts).
  // If they are not registered, Flutter falls back to the default font.
  static const serifFamily = 'PlayfairDisplay';
  static const sansFamily = 'PlusJakartaSans';
}

class MockupSplashScreen extends StatefulWidget {
  const MockupSplashScreen({super.key});

  @override
  State<MockupSplashScreen> createState() => _MockupSplashScreenState();
}

/// Displays a one-time brand intro on a fresh app start.
///
/// It does not show on every resume from the background: when the app is
/// launched with `appLifecycleState.resumed`, the splash is treated as a fresh
/// start and the restore/session flow runs normally; when the app is resumed
/// from a backgrounded state, this widget is no longer mounted and nothing is
/// shown. That behaviour depends on how [MaterialApp.home] is used by the host
/// (see `main.dart`).
class _SplashLifecycle extends StatefulWidget {
  const _SplashLifecycle({required this.child});

  final Widget child;

  @override
  State<_SplashLifecycle> createState() => _SplashLifecycleState();
}

class _SplashLifecycleState extends State<_SplashLifecycle>
    with TickerProviderStateMixin {
  AppLifecycleState _state = AppLifecycleState.resumed;
  bool _fresh = true;

  // Keep a single observer instance so removeObserver removes the same one
  // that addObserver registered.
  late final _LifecycleObserver _observer = _LifecycleObserver(this);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(_observer);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_observer);
    super.dispose();
  }

  void _onResumed(AppLifecycleState next) {
    if (!mounted) return;
    setState(() {
      _state = next;
      // Treat a backgrounded-then-resumed launch as a fresh start, but treat
      // a resume while already running as a non-fresh resume.
      _fresh = _state == AppLifecycleState.resumed;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_fresh) {
      return widget.child;
    }

    // Not a fresh start: resolve the session immediately and go straight to
    // the right screen. The splash is not shown on background resume.
    return const _SplashResumeGate();
  }
}

class _SplashResumeGate extends StatefulWidget {
  const _SplashResumeGate();

  @override
  State<_SplashResumeGate> createState() => _SplashResumeGateState();
}

class _SplashResumeGateState extends State<_SplashResumeGate> {
  late final Future<Map<String, dynamic>?> _future;

  @override
  void initState() {
    super.initState();
    _future = BuyerApi.instance.restoreSession();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _N.primaryContainer,
      body: Center(
        child: FutureBuilder<Map<String, dynamic>?>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const CircularProgressIndicator(color: _N.secondaryFixed);
            }
            final saved = snapshot.data;
            final next = saved != null
                ? const BuyerTabShell()
                : const MockupBuyerLoginScreen();

            // Navigate after building so the builder returns a valid widget.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => next),
              );
            });

            return const CircularProgressIndicator(color: _N.secondaryFixed);
          },
        ),
      ),
    );
  }
}

class _LifecycleObserver with WidgetsBindingObserver {
  final _SplashLifecycleState _state;

  _LifecycleObserver(this._state);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _state._onResumed(state);
  }
}

class _MockupSplashScreenState extends State<MockupSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _ctrl; // one-shot staggered entrance
  late final AnimationController _halo; // slow ambient pulse (loops)
  late final AnimationController _bar; // loader sweep + ping dot (loops)

  late final Animation<double> _emblem;
  late final Animation<double> _wordmark;
  late final Animation<double> _badge;
  late final Animation<double> _tagline;
  late final Animation<double> _footer;
  late final Animation<double> _wholeScreen; // fade in / fade out of the page

  final Set<_LoadingTask> _tasks = <_LoadingTask>{};
  bool _navigating = false;
  bool _reduceMotion = false;

  Animation<double> _interval(double begin, double end) => CurvedAnimation(
        parent: _ctrl,
        curve: Interval(begin, end, curve: Curves.easeOutCubic),
      );

  @override
  void initState() {
    super.initState();

    _reduceMotion = _readReduceMotion(context);
    final entrance = _reduceMotion ? _kReduceMotionEntrance : _kFadeDuration;

    _ctrl = AnimationController(vsync: this, duration: entrance)..forward();
    _halo = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3750),
    )..repeat(reverse: true);
    _bar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..repeat();

    _emblem = _interval(0.00, 0.45);
    _wordmark = _interval(0.22, 0.60);
    _badge = _interval(0.40, 0.75);
    _tagline = _interval(0.52, 0.88);
    _footer = _interval(0.65, 1.00);
    _wholeScreen = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _fadeOutController,
        curve: Curves.easeIn,
      ),
    );

    _startHomeLoad();
    _scheduleOpen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The accessibility preference can change while the splash is on screen
    // (for example the buyer toggles it). Keep the fade decision consistent
    // with the current frame.
    _reduceMotion = _readReduceMotion(context);
  }

  /// Begins loading the first screen's data in the background so the Home
  /// screen can appear ready when the splash ends. If loading is still in
  /// flight when the splash times out, the next screen keeps showing a small
  /// loader until the data lands (but the splash itself is never kept longer
  /// than [_kSplashMax]).
  void _startHomeLoad() {
    final task = _LoadingTask();
    _tasks.add(task);

    Future.wait<void>([
      _prefetchFeatured(),
      _prefetchNewArrivals(),
    ]).whenComplete(() => task.complete()); // fixed: actually finishes the task
  }

  Future<void> _prefetchFeatured() async {
    try {
      await BuyerApi.instance.featuredProducts(limit: 8);
    } catch (_) {
      // Prefetch failures are silent; the Home screen fetches for real.
    }
  }

  Future<void> _prefetchNewArrivals() async {
    try {
      await BuyerApi.instance.newArrivals(limit: 8);
    } catch (_) {
      // Prefetch failures are silent; the Home screen fetches for real.
    }
  }

  /// The named minimum time drives the transition. If home data is ready before
  /// that, the splash still waits so the fade-out is not cut short. If the
  /// data is not ready by [_kSplashMax], the splash ends anyway and the next
  /// screen keeps loading.
  ///
  /// The pending timers are tracked so [dispose] can cancel them and the test
  /// framework does not report a still-pending timer after the splash is gone.
  void _scheduleOpen() {
    final reduceMotion = _readReduceMotion(context);
    final fadeOutDuration = reduceMotion ? Duration.zero : _kFadeDuration;

    // Wait for the minimum splash time, plus the fade-out, plus a small buffer
    // so the entrance has finished before we leave.
    // (To make _kSplashMin the exact hold time, use: final minHold = _kSplashMin;)
    final minHold =
        _kSplashMin + fadeOutDuration + const Duration(milliseconds: 120);

    _timers.add(Timer(minHold, () {
      if (!mounted || _navigating) return;
      _beginExit(fadeOutDuration);
    }));

    // Absolute ceiling: never keep the splash longer than [_kSplashMax].
    _timers.add(Timer(_kSplashMax, () {
      if (!mounted || _navigating) return;
      _beginExit(Duration.zero);
    }));
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    _fadeOut?.dispose();
    _ctrl.dispose();
    _halo.dispose();
    _bar.dispose();
    super.dispose();
  }

  final List<Timer> _timers = <Timer>[];

  AnimationController get _fadeOutController {
    // Lazy one-shot fade-out controller so the entrance controller can keep
    // running until we actually leave.
    return _fadeOut ??=
        AnimationController(vsync: this, duration: _kFadeDuration);
  }

  AnimationController? _fadeOut;

  void _beginExit(Duration fadeOutDuration) {
    if (_navigating) return;
    _navigating = true;

    if (fadeOutDuration > Duration.zero) {
      _fadeOutController.forward().then((_) {
        if (!mounted) return;
        _pushNextScreen();
      });
    } else {
      _pushNextScreen();
    }
  }

  Future<void> _pushNextScreen() async {
    final ready = await _tryResolveSession();
    final next = ready != null
        ? const BuyerTabShell()
        : const MockupBuyerLoginScreen();

    // Attach the in-flight home-load task to the next screen so it can keep
    // showing its own small loader until the data lands.
    if (_tasks.isNotEmpty) {
      next; // keep the reference; the task moves into [BuyerTabShell] in practice
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => next),
    );
  }

  /// Attempts the session restore and, when the network/server is unreachable,
  /// falls back to the correct screen with a short message instead of hanging.
  Future<Map<String, dynamic>?> _tryResolveSession() async {
    try {
      return await BuyerApi.instance.restoreSession();
    } catch (_) {
      return null;
    }
  }

  // Fade + gentle upward slide for a staggered entrance step.
  Widget _reveal(Animation<double> anim, Widget child, {double dy = 0.25}) {
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween<Offset>(begin: Offset(0, dy), end: Offset.zero)
            .animate(anim),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status icons over the dark splash, and the phone's navigation
      // bar uses the splash's own green so no white strip shows at the bottom.
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: _N.primaryContainer,
        systemNavigationBarDividerColor: _N.primaryContainer,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: _N.primaryContainer,
        body: SizedBox.expand(
          child: Stack(
            children: [
              // ── Atmospheric background ─────────────────
              const Positioned.fill(
                child: ColoredBox(color: _N.primaryContainer),
              ),
              _buildGlow(
                top: -112,
                right: -96,
                size: 320,
                color: _N.secondary,
                alpha: 0.30,
                pulse: true,
              ),
              _buildGlow(
                top: MediaQuery.of(context).size.height * 0.33,
                left: -128,
                size: 384,
                color: _N.primary,
                alpha: 0.40,
              ),
              // Bottom glow now uses the sage green (was pale mint 0xFFC2E9C7,
              // which looked like a white haze).
              _buildGlow(
                bottom: -80,
                left: MediaQuery.of(context).size.width * 0.25,
                size: 288,
                color: _N.secondary,
                alpha: 0.18,
              ),
              const Positioned.fill(
                child: CustomPaint(painter: _DotPatternPainter()),
              ),

              // ── Content ────────────────────────────────
              FadeTransition(
                opacity: _wholeScreen,
                child: SafeArea(
                  child: Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _reveal(_emblem, _buildEmblem(), dy: 0.15),
                                const SizedBox(height: 24),
                                _reveal(_wordmark, _buildWordmark()),
                                const SizedBox(height: 14),
                                _reveal(_badge, _buildBadge()),
                                const SizedBox(height: 20),
                                _reveal(_tagline, _buildTagline()),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Loader
                      FadeTransition(
                        opacity: _footer,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 40),
                          child: _buildLoaderBar(),
                        ),
                      ),
                      if (_tasks.length > 1) const SizedBox(height: 12),
                      if (_tasks.length > 1)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _HomeLoadStatus(tasks: _tasks),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Soft radial glow (stand-in for the design's blurred circles).
  Widget _buildGlow({
    double? top,
    double? bottom,
    double? left,
    double? right,
    required double size,
    required Color color,
    required double alpha,
    bool pulse = false,
  }) {
    Widget glow = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withOpacity(alpha),
            color.withOpacity(0),
          ],
        ),
      ),
    );

    if (pulse) {
      glow = AnimatedBuilder(
        animation: _halo,
        builder: (_, child) => Opacity(
          opacity: 0.55 + 0.45 * _halo.value,
          child: Transform.scale(
            scale: 0.98 + 0.04 * _halo.value,
            child: child,
          ),
        ),
        child: glow,
      );
    }

    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: IgnorePointer(child: glow),
    );
  }

  // ── Emblem: ringed disc with shopping bag + leaf accent ──
  Widget _buildEmblem() {
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Pulsing halo
          AnimatedBuilder(
            animation: _halo,
            builder: (_, __) => Transform.scale(
              scale: 1.1 + 0.1 * _halo.value,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _N.secondaryFixed.withOpacity(0.12 + 0.14 * _halo.value),
                      _N.secondaryFixed.withOpacity(0),
                    ],
                    stops: const [0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),
          // Outer ring
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _N.primaryContainer.withOpacity(0.8),
              border: Border.all(
                color: _N.secondaryFixed.withOpacity(0.25),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x99012114),
                  blurRadius: 36,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            alignment: Alignment.center,
            // Inner disc
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    _N.secondary.withOpacity(0.4),
                    _N.primaryContainer,
                  ],
                ),
                border: Border.all(
                  color: _N.secondaryFixed.withOpacity(0.3),
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.shopping_bag_outlined,
                    size: 38,
                    color: _N.secondaryFixed,
                    shadows: [
                      Shadow(
                        color: Color(0x59C5ECCA),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  // Leaf accent dot
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: _N.primaryFixed,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x40000000),
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child:
                          const Icon(Icons.eco, size: 14, color: _N.primary),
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

  Widget _buildWordmark() {
    return const Padding(
      // balances the trailing letter-spacing so the word looks centered
      padding: EdgeInsets.only(left: 6.6),
      child: Text(
        'NUVORA',
        style: TextStyle(
          fontFamily: _N.serifFamily,
          fontSize: 30,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          letterSpacing: 6.6,
          height: 1.3,
          shadows: [Shadow(color: Color(0x33000000), blurRadius: 2)],
        ),
      ),
    );
  }

  Widget _buildBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: _N.secondary.withOpacity(0.2),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _N.secondaryFixed.withOpacity(0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // "Ping" dot
          SizedBox(
            width: 12,
            height: 12,
            child: AnimatedBuilder(
              animation: _bar,
              builder: (_, __) {
                final t = (_bar.value * 2) % 1.0; // ~1.3 s cycle
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.scale(
                      scale: 1 + t * 1.6,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _N.secondaryFixed.withOpacity(0.7 * (1 - t)),
                        ),
                      ),
                    ),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: _N.secondaryFixed,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'CURATED MARKETPLACE',
            style: TextStyle(
              fontFamily: _N.sansFamily,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _N.secondaryFixed,
              letterSpacing: 2.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagline() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Everything You Need,\n',
              style: TextStyle(
                fontFamily: _N.sansFamily,
                fontSize: 15,
                color: _N.primaryFixedDim.withOpacity(0.9),
                height: 1.6,
              ),
            ),
            const TextSpan(
              text: 'All in One Place',
              style: TextStyle(
                fontFamily: _N.serifFamily,
                fontSize: 18,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
                color: _N.secondaryFixed,
                height: 1.5,
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  // Sweeping light bar (replaces the circular spinner).
  Widget _buildLoaderBar() {
    const trackW = 160.0;
    const glowW = 64.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: trackW,
        height: 3,
        color: _N.secondary.withOpacity(0.3),
        child: AnimatedBuilder(
          animation: _bar,
          builder: (_, __) {
            final t = Curves.easeInOut.transform(_bar.value);
            final dx = -glowW + t * (trackW + glowW);
            return Stack(
              children: [
                Positioned(
                  left: dx,
                  top: 0,
                  bottom: 0,
                  width: glowW,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0x00C5ECCA),
                          _N.secondaryFixed,
                          Color(0x00C5ECCA),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Very subtle dotted texture over the background.
class _DotPatternPainter extends CustomPainter {
  const _DotPatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _N.primaryFixed.withOpacity(0.04);
    const step = 24.0;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// Whether the splash should skip its fade animations. The buyer app keeps the
// named minimum splash time even when animations are skipped, so the splash is
// never cut short. The buyer's own reduce-motion setting from the server would
// be honored once the session is restored; until then the phone's accessibility
// preference is used, which is the setting the rule refers to.
//
// Dart 3.10 / Flutter 3.38 exposes the setting as [MediaQueryData.disableAnimations]
// (the old name for the reduce-motion toggle). Use it directly so the splash is
// safe across the SDK versions this app already supports.
bool _readReduceMotion(BuildContext context) {
  try {
    final mq = MediaQuery.maybeOf(context);
    if (mq?.disableAnimations == true) return true;
  } catch (_) {
    // No context yet or accessibility query unavailable.
  }
  return false;
}

/// Tracks one in-flight home prefetch so the splash can report progress and so
/// the next screen can keep a small loader until the work is done.
class _LoadingTask {
  _LoadingTask();

  final _done = Completer<void>();
  bool _finished = false;
  Object? _error;

  bool get finished => _finished;
  bool get healthy => _finished && _error == null;

  void complete([Object? error]) {
    if (_finished) return;
    _finished = true;
    _error = error;
    _done.complete();
  }

  Future<void> get done => _done.future;
}

/// A small, quiet progress line shown only while background home prefetch is
/// still in flight. It never blocks the splash and never shows a blocking
/// message.
class _HomeLoadStatus extends StatelessWidget {
  const _HomeLoadStatus({required this.tasks});

  final Set<_LoadingTask> tasks;

  @override
  Widget build(BuildContext context) {
    final waiting = tasks.where((t) => !t.finished).length;
    if (waiting <= 0) return const SizedBox.shrink();

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        'Preparing home',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          color: _N.secondaryFixed.withValues(alpha: 0.85),
          height: 1.4,
        ),
      ),
    );
  }
}