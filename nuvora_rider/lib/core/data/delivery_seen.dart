import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which brand-new assignments the rider has already opened.
///
/// This is a device-only state and never touches the delivery data the Station
/// Hub owns: closing the app keeps it, clearing the app data forgets it.
class DeliverySeenStore {
  DeliverySeenStore._();

  static final DeliverySeenStore instance = DeliverySeenStore._();

  static const String _key = 'rider_seen_new_deliveries';

  final Set<String> _seen = <String>{};
  String _scope = 'rider';
  bool _loaded = false;

  bool get loaded => _loaded;

  /// Keys are scoped to the signed-in rider so a different rider using the
  /// same phone does not inherit this rider's seen marks.
  String keyFor(String assignment, int id) => '$_scope:$assignment:$id';

  bool isSeen(String key) => _seen.contains(key);

  Future<void> load({String? riderScope}) async {
    final scope = (riderScope ?? 'rider').trim();
    if (_loaded && scope == _scope) return;

    _scope = scope.isEmpty ? 'rider' : scope;
    _seen.clear();

    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('$_key:$_scope') ?? const [];
      _seen.addAll(stored);
    } catch (_) {
      // No preferences plugin (e.g. a widget test): start with nothing seen.
    }

    _loaded = true;
  }

  Future<void> markSeen(String key) async {
    if (!_seen.add(key)) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$_key:$_scope', _seen.toList());
    } catch (_) {
      // The mark only lives for this session when storage is unavailable.
    }
  }
}
