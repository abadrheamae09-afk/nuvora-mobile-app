// ============================================================
// buyer_recent_searches.dart
// The terms this buyer searched for, kept on the device.
//
// Recent searches only matter on the next visit, so they stay in
// shared_preferences instead of travelling to the server. Newest
// first, case-insensitively de-duplicated and capped so the list
// never grows forever.
// ============================================================

import 'package:shared_preferences/shared_preferences.dart';

class BuyerRecentSearches {
  BuyerRecentSearches._();

  static const String _key = 'buyer_recent_searches';

  /// How many terms the search screen shows.
  static const int limit = 8;

  /// The saved terms, newest first.
  static Future<List<String>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_key) ?? const <String>[];

      return [
        for (final term in saved)
          if (term.trim().length >= 2) term.trim(),
      ].take(limit).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Removes every term kept on this device.
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {
      // No preferences plugin (widget tests): nothing to clear.
    }
  }

  /// Records [term] as the newest search and returns the new list.
  static Future<List<String>> add(String term) async {
    final clean = term.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.length < 2) return all();

    final existing = await all();
    final lowered = clean.toLowerCase();

    final next = <String>[
      clean,
      ...existing.where((entry) => entry.toLowerCase() != lowered),
    ].take(limit).toList();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, next);
    } catch (_) {
      // No preferences plugin (widget tests): this session's list still works.
    }

    return next;
  }
}
