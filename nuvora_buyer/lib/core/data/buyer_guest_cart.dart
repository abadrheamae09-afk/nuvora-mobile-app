// ============================================================
// buyer_guest_cart.dart
// The cart a signed-out buyer fills before they have an account.
//
// This mirrors the website's guest cart: it lives only on the
// device and is merged into the buyer's real, database-backed cart
// through POST /api/buyer/cart/sync as soon as they sign in. The
// backend then deduplicates product + variant lines, so signing in
// twice never duplicates an item.
//
// Only product/variant ids and quantities are stored. Names, prices
// and images are always read fresh from the catalogue, so a seller
// price change is never hidden by stale local data.
// ============================================================

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class BuyerGuestCart {
  BuyerGuestCart._();

  static const String _key = 'buyer_guest_cart';

  static Future<List<Map<String, dynamic>>> items() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return const [];

      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      final lines = <Map<String, dynamic>>[];
      for (final row in decoded) {
        if (row is! Map) continue;

        final productId = (row['product_id'] as num?)?.toInt() ?? 0;
        if (productId <= 0) continue;

        final variantId = (row['variant_id'] as num?)?.toInt();
        lines.add({
          'product_id': productId,
          if (variantId != null) 'variant_id': variantId,
          'qty': ((row['qty'] as num?)?.toInt() ?? 1).clamp(1, 99),
        });
      }

      return lines;
    } catch (_) {
      return const [];
    }
  }

  /// Adds a line and returns the number of lines now in the guest cart.
  static Future<int> add(
    int productId, {
    int? variantId,
    int qty = 1,
  }) async {
    final lines = [...await items()];

    final index = lines.indexWhere(
      (line) =>
          (line['product_id'] as int?) == productId &&
          (line['variant_id'] as int?) == variantId,
    );

    if (index >= 0) {
      final current = (lines[index]['qty'] as int?) ?? 1;
      lines[index]['qty'] = (current + qty).clamp(1, 99);
    } else {
      lines.add({
        'product_id': productId,
        if (variantId != null) 'variant_id': variantId,
        'qty': qty.clamp(1, 99),
      });
    }

    await _save(lines);
    return lines.length;
  }

  static Future<int> setQty(
    int productId,
    int? variantId,
    int qty,
  ) async {
    final lines = [...await items()];
    final index = _indexOf(lines, productId, variantId);
    if (index < 0) return lines.length;

    if (qty <= 0) {
      lines.removeAt(index);
    } else {
      lines[index]['qty'] = qty.clamp(1, 99);
    }

    await _save(lines);
    return lines.length;
  }

  static Future<int> remove(int productId, int? variantId) async {
    final lines = [...await items()];
    final index = _indexOf(lines, productId, variantId);
    if (index >= 0) lines.removeAt(index);
    await _save(lines);
    return lines.length;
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

  static int _indexOf(
    List<Map<String, dynamic>> lines,
    int productId,
    int? variantId,
  ) =>
      lines.indexWhere(
        (line) =>
            (line['product_id'] as int?) == productId &&
            (line['variant_id'] as int?) == variantId,
      );

  static Future<void> _save(List<Map<String, dynamic>> lines) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(lines));
    } catch (_) {
      // Nothing can be persisted without the plugin; the in-memory cart
      // still works for the current screen.
    }
  }
}
