// ============================================================
// home_header.dart
// Pinned forest-green header: brand row (bag + NUVORA), the real
// cart / message counts, and the full-width search pill.
//
// The search pill opens the same search screen the home screen
// always opened; the icons open the same cart and inbox screens
// the shared top actions use. Counts come from BuyerNavCounts,
// which reads the existing buyer summary endpoint.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/navigation/buyer_nav_bar.dart';
import '../../dashboard/mockup_screens/cart_screen.dart';
import '../../dashboard/mockup_screens/messages_screen.dart';
import 'home_theme.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.onSearchTap,
    this.searchHint = 'Search vouchers, flash deals, brands...',
  });

  final VoidCallback onSearchTap;
  final String searchHint;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      backgroundColor: HomeColors.forest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      toolbarHeight: 56,
      titleSpacing: 12,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.shopping_bag_outlined,
            size: 24,
            color: HomeColors.emeraldLight,
          ),
          const SizedBox(width: 8),
          Text(
            'NUVORA',
            style: homePlayfair(
              size: 22,
              weight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 2.6,
              height: 1,
            ),
          ),
        ],
      ),
      actions: const [
        _HeaderAction(
          label: 'Messages',
          icon: Icons.chat_bubble_outline_rounded,
          count: _HeaderCount.messages,
          destination: _HeaderDestination.messages,
        ),
        _HeaderAction(
          label: 'Cart',
          icon: Icons.shopping_cart_outlined,
          count: _HeaderCount.cart,
          destination: _HeaderDestination.cart,
        ),
        SizedBox(width: 8),
      ],
      // Search pill: 24px above, 44px tall, 24px of green below.
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(92),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 24, 12, 24),
          child: _SearchPill(hint: searchHint, onTap: onSearchTap),
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          children: [
            const SizedBox(width: 14),
            const Icon(Icons.search_rounded, size: 20, color: HomeColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: homeJakarta(size: 12.5, color: HomeColors.muted),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onTap,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Icon(
                  Icons.photo_camera_outlined,
                  size: 20,
                  color: HomeColors.forest,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _HeaderDestination { messages, cart }

enum _HeaderCount { messages, cart }

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.label,
    required this.icon,
    required this.count,
    required this.destination,
  });

  final String label;
  final IconData icon;
  final _HeaderCount count;
  final _HeaderDestination destination;

  @override
  Widget build(BuildContext context) {
    final notifier = switch (count) {
      _HeaderCount.messages => BuyerNavCounts.messages,
      _HeaderCount.cart => BuyerNavCounts.cart,
    };

    return ValueListenableBuilder<int>(
      valueListenable: notifier,
      builder: (context, value, _) {
        final badge = value > 99 ? '99+' : '$value';

        return Semantics(
          button: true,
          label: value > 0 ? '$label, $value' : label,
          child: SizedBox(
            width: 38,
            height: 48,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                IconButton(
                  tooltip: label,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => destination == _HeaderDestination.cart
                          ? const MockupCartScreen()
                          : const MockupMessagesScreen(),
                    ),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 38,
                    height: 48,
                  ),
                  iconSize: 22,
                  icon: Icon(icon, size: 22, color: Colors.white),
                ),
                if (value > 0)
                  Positioned(
                    top: 8,
                    right: 1,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 15),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: HomeColors.red,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        badge,
                        textAlign: TextAlign.center,
                        style: homeJakarta(
                          size: 9,
                          weight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.2,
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
