// ============================================================
// mockup_bottom_nav.dart
// Legacy preview shell used by the design gallery. It now renders
// the one shared BuyerNavBar so there is only one buyer navigation
// design (Home, Wishlist, Notifications, Account).
// ============================================================

import 'package:flutter/material.dart';

import '../../core/navigation/buyer_nav_bar.dart';

class MockupBottomNav extends StatelessWidget {
  const MockupBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const List<BuyerTab> _tabs = [
    BuyerTab.home,
    BuyerTab.wishlist,
    BuyerTab.notifications,
    BuyerTab.account,
  ];

  @override
  Widget build(BuildContext context) {
    final index = currentIndex.clamp(0, _tabs.length - 1);
    return BuyerNavBar(current: _tabs[index]);
  }
}

/// Convenience scaffold that wraps a preview body with the shared bar.
class MockupShell extends StatelessWidget {
  const MockupShell({
    super.key,
    required this.child,
    this.initialIndex = 0,
    this.onIndexChanged,
  });

  final Widget child;
  final int initialIndex;
  final ValueChanged<int>? onIndexChanged;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: MockupBottomNav(
        currentIndex: initialIndex,
        onTap: (i) => onIndexChanged?.call(i),
      ),
    );
  }
}
