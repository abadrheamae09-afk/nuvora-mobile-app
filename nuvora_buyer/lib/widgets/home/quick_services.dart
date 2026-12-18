// ============================================================
// quick_services.dart
// White card with four quick-service shortcuts: Flash Deals,
// Free Shipping, Vouchers and Live. Each tile is a tinted 48x48
// rounded square with a tiny corner badge and an 11px label.
//
// UI only. The home screen passes the same "not available in the
// app yet" handler the old shortcut grid used.
// ============================================================

import 'package:flutter/material.dart';

import 'home_theme.dart';

class QuickServices extends StatelessWidget {
  const QuickServices({super.key, required this.onTap});

  /// Receives the shortcut label, exactly like the previous grid.
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        decoration: BoxDecoration(
          color: HomeColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HomeColors.hairlineSoft),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ServiceTile(
                icon: Icons.bolt_rounded,
                label: 'Flash Deals',
                badge: 'HOT',
                badgeColor: HomeColors.red,
                foreground: const Color(0xFFD97706),
                background: const Color(0xFFFFFBEB),
                border: const Color(0x99FDE68A),
                onTap: () => onTap('Flash Deals'),
              ),
            ),
            Expanded(
              child: _ServiceTile(
                icon: Icons.local_shipping_outlined,
                label: 'Free Shipping',
                badge: '₱0',
                badgeColor: const Color(0xFF059669),
                foreground: HomeColors.emerald,
                background: const Color(0xFFECFDF5),
                border: const Color(0x99A7F3D0),
                onTap: () => onTap('Free Shipping'),
              ),
            ),
            Expanded(
              child: _ServiceTile(
                icon: Icons.confirmation_number_outlined,
                label: 'Vouchers',
                badge: '50%',
                badgeColor: HomeColors.red,
                foreground: const Color(0xFFEA580C),
                background: const Color(0xFFFFF7ED),
                border: const Color(0x99FED7AA),
                onTap: () => onTap('Vouchers'),
              ),
            ),
            Expanded(
              child: _ServiceTile(
                icon: Icons.live_tv_outlined,
                label: 'Live',
                badge: 'LIVE',
                badgeColor: const Color(0xFFDC2626),
                foreground: const Color(0xFFDC2626),
                background: const Color(0xFFFEF2F2),
                border: const Color(0x99FECACA),
                onTap: () => onTap('Live'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.icon,
    required this.label,
    required this.badge,
    required this.badgeColor,
    required this.foreground,
    required this.background,
    required this.border,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String badge;
  final Color badgeColor;
  final Color foreground;
  final Color background;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: border),
                  ),
                  child: Icon(icon, size: 24, color: foreground),
                ),
                Positioned(
                  top: -6,
                  right: -7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge,
                      style: homeJakarta(
                        size: 8,
                        weight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: homeJakarta(
                  size: 11,
                  weight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
