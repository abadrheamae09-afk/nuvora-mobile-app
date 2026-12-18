// ============================================================
// category_pills.dart
// Sticky pill row under the header. The selected pill fills with
// the forest green; the rest are white with a hairline outline.
//
// The home screen owns the selected index. Selecting a pill only
// changes the highlight — the app has no category-filter endpoint
// on Home, so nothing is fetched and no route changes.
// ============================================================

import 'package:flutter/material.dart';

import 'home_theme.dart';

const List<String> homeCategoryLabels = [
  'Daily Discover',
  '🔥 Trending',
  '👗 Fashion',
  '✨ Beauty',
  '🎧 Gadgets',
  '🏡 Home',
];

class CategoryPillsHeader extends SliverPersistentHeaderDelegate {
  const CategoryPillsHeader({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  static const double _height = 48;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: _height,
      color: HomeColors.background,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: homeCategoryLabels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final active = i == selected;
          final label = homeCategoryLabels[i];

          return GestureDetector(
            onTap: () => onSelect(i),
            behavior: HitTestBehavior.opaque,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: active ? HomeColors.forest : Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: active ? null : Border.all(color: HomeColors.hairline),
              ),
              child: Text(
                label,
                style: homeJakarta(
                  size: 12,
                  weight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? Colors.white : HomeColors.inkSoft,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  bool shouldRebuild(covariant CategoryPillsHeader oldDelegate) =>
      oldDelegate.selected != selected || oldDelegate.onSelect != onSelect;
}
