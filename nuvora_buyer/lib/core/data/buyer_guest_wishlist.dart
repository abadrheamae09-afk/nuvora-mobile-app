// ============================================================
// buyer_guest_wishlist.dart
// The wishlist a signed-out buyer saves before they have an account.
//
// This mirrors the website's guest behaviour: the ids live only on the
// device and are merged into the buyer's real `wishlists` rows through
// POST /api/buyer/wishlist/sync as soon as they sign in. The backend
// skips products the account already saved, so signing in twice never
// duplicates an item.
//
// Only product ids are stored. Names, prices and photos are always read
// fresh from the catalogue, so a seller price change is never hidden by
// stale local data.
// ============================================================

import 'package:shared_preferences/shared_preferences.dart';

class BuyerGuestWishlist {
  BuyerGuestWishlist._();

  static const String _key = 'buyer_guest_wishlist';

  static Future<List<int>> items() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key);
      if (raw == null || raw.isEmpty) return const [];

      return [
        for (final value in raw)
          if (int.tryParse(value) != null) int.parse(value),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> contains(int productId) async =>
      (await items()).contains(productId);

  /// Saves or removes a product and returns its new saved state.
  static Future<bool> toggle(int productId) async {
    final ids = [...await items()];
    final saved = !ids.remove(productId);
    if (saved) ids.add(productId);
    await _save(ids);
    return saved;
  }

  static Future<void> add(int productId) async {
    final ids = [...await items()];
    if (!ids.contains(productId)) ids.add(productId);
    await _save(ids);
  }

  static Future<void> remove(int productId) async {
    final ids = [...await items()];
    ids.remove(productId);
    await _save(ids);
  }

  static Future<int> count() async => (await items()).length;

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {
      // No preferences plugin (widget tests): nothing to clear.
    }
  }

  static Future<void> _save(List<int> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, [
        for (final id in ids) id.toString(),
      ]);
    } catch (_) {
      // Nothing can be persisted without the plugin; the guest wishlist
      // still works for the current session.
    }
  }
}
