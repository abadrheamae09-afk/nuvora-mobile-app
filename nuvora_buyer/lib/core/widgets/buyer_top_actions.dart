// ============================================================
// buyer_top_actions.dart
// Cart · Messages · Notifications, in that order, for every main
// buyer screen's top bar.
//
// All three use the same 48 x 48 touch target, icon size and badge
// style as the existing notification button. Counts come from the
// existing buyer summary; nothing is hard-coded. Badges hide at 0
// and show "99+" above 99.
// ============================================================

import 'package:flutter/material.dart';

import '../navigation/buyer_nav_bar.dart';
import '../../dashboard/mockup_screens/cart_screen.dart';
import '../../dashboard/mockup_screens/messages_screen.dart';

class BuyerTopActions extends StatefulWidget {
  const BuyerTopActions({
    super.key,
    this.iconColor = const Color(0xFF173628),
  });

  /// Matches the top bar on the screen that hosts the actions.
  final Color iconColor;

  @override
  State<BuyerTopActions> createState() => _BuyerTopActionsState();
}

class _BuyerTopActionsState extends State<BuyerTopActions> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => BuyerNavCounts.refresh());
  }

  void _open(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TopAction(
          label: 'Cart',
          icon: Icons.shopping_cart_outlined,
          count: BuyerNavCounts.cart,
          color: widget.iconColor,
          onTap: () => _open(const MockupCartScreen()),
        ),
        const SizedBox(width: 2),
        _TopAction(
          label: 'Messages',
          icon: Icons.chat_bubble_outline_rounded,
          count: BuyerNavCounts.messages,
          color: widget.iconColor,
          onTap: () => _open(const MockupMessagesScreen()),
        ),
        const SizedBox(width: 2),
        _TopAction(
          label: 'Notifications',
          icon: Icons.notifications_none_rounded,
          count: BuyerNavCounts.notifications,
          color: widget.iconColor,
          onTap: () => openBuyerTab(context, BuyerTab.notifications),
        ),
      ],
    );
  }
}

class _TopAction extends StatelessWidget {
  const _TopAction({
    required this.label,
    required this.icon,
    required this.count,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final ValueNotifier<int> count;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: count,
      builder: (context, value, _) {
        final countLabel = value <= 0 ? '' : ', $value unread';
        final badgeText = value > 99 ? '99+' : '$value';

        return Semantics(
          button: true,
          label: '$label$countLabel',
          child: SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              tooltip: label,
              onPressed: onTap,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: 48,
                height: 48,
              ),
              iconSize: 22,
              icon: value > 0
                  ? Badge(
                      backgroundColor: const Color(0xFFDC2626),
                      textColor: Colors.white,
                      label: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 9,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: Icon(icon, size: 22, color: color),
                    )
                  : Icon(icon, size: 22, color: color),
            ),
          ),
        );
      },
    );
  }
}
