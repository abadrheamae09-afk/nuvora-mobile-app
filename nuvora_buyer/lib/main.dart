import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dashboard/mockup_screens/splash_screen.dart';

/// One system-bar style for the whole app (the buyer app is light only):
/// transparent status bar with dark icons, and a WHITE Android navigation
/// bar (the back / home / recents buttons) with dark icons.
const SystemUiOverlayStyle _buyerSystemUi = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarDividerColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(_buyerSystemUi);

  runApp(const NuvoraBuyerApp());
}

class NuvoraBuyerApp extends StatelessWidget {
  const NuvoraBuyerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nuvora Buyer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF143628)),
        useMaterial3: true,
      ),
      // Every route keeps the same system-bar style. The strip under the
      // Android navigation buttons is painted white so the bar still looks
      // white on Android 15+, which ignores systemNavigationBarColor in
      // edge-to-edge mode and would otherwise show the page behind it.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: _buyerSystemUi,
        child: _WhiteSystemNavigationBar(
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      // The splash is shown only on a fresh app start. On a resume from the
      // background it is skipped (the session is resolved immediately) so the
      // buyer does not see the brand intro again.
      home: const _SplashLifecycleGate(
        child: MockupSplashScreen(),
      ),
    );
  }
}

/// Wraps the splash so it is shown only on a fresh start. On a resume from the
/// background the session is resolved immediately and the buyer is taken to the
/// right screen without seeing the brand intro again.
class _SplashLifecycleGate extends StatelessWidget {
  const _SplashLifecycleGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The splash screen itself now owns the fresh-vs-resume logic and the
    // background Home prefetch. Keep this wrapper thin so the lifecycle story
    // stays in one place.
    return child;
  }
}

/// Paints the phone's navigation-bar inset white, behind the system
/// buttons. Screens already keep their content above this inset (their
/// bottom bars use SafeArea), so nothing interactive is covered.
class _WhiteSystemNavigationBar extends StatelessWidget {
  const _WhiteSystemNavigationBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    if (inset <= 0) return child;

    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: inset,
          child: const IgnorePointer(child: ColoredBox(color: Colors.white)),
        ),
      ],
    );
  }
}
