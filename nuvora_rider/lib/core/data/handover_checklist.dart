import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/rider_api.dart';
import 'rider_session.dart';
import 'rider_work.dart';

/// The three things the rider checks before handing a parcel to the hub.
///
/// Each item keeps the server's own key, so the record the Station Hub and the
/// seller can read later matches what was ticked on the phone.
enum HandoverChecklistItem {
  waybill(
    key: 'waybill',
    label: 'Parcel matches the waybill and the product',
  ),
  seal(key: 'seal', label: 'Seal is intact and not tampered'),
  condition(
    key: 'condition',
    label: 'Parcel is in good condition (no damage or leak)',
  );

  const HandoverChecklistItem({required this.key, required this.label});

  /// The item key the rider API stores.
  final String key;

  /// The wording shown on the checklist card.
  final String label;
}

/// What the rider has ticked for one parcel.
///
/// Only the rider's own checklist lives here. The parcel rows themselves are
/// never touched, so no parcel status can change because a box was ticked.
class HandoverChecklistState {
  HandoverChecklistState({Set<String>? checked, Map<String, String>? times})
    : _checked = checked ?? <String>{},
      _times = times ?? <String, String>{};

  final Set<String> _checked;
  final Map<String, String> _times;

  bool isChecked(HandoverChecklistItem item) => _checked.contains(item.key);

  /// How many of the three items are ticked.
  int get done =>
      HandoverChecklistItem.values.where((item) => isChecked(item)).length;

  bool get isComplete => done == HandoverChecklistItem.values.length;

  /// The moment the server saved the tick, in Philippine time, when it has it.
  String? checkedAt(HandoverChecklistItem item) => _times[item.key];

  Set<String> get checkedKeys => Set.unmodifiable(_checked);

  void tick(HandoverChecklistItem item, bool value) {
    if (value) {
      _checked.add(item.key);
    } else {
      _checked.remove(item.key);
    }
  }

  void stamp(HandoverChecklistItem item, String? at) {
    if (at == null || at.isEmpty) {
      _times.remove(item.key);
    } else {
      _times[item.key] = at;
    }
  }

  /// Keeps ticks the phone already had, so a save that failed on a weak signal
  /// is never thrown away by the next server answer.
  void keepTicked(Iterable<String> keys) {
    for (final key in keys) {
      if (HandoverChecklistItem.values.any((item) => item.key == key)) {
        _checked.add(key);
      }
    }
  }

  void replaceFrom(Map<dynamic, dynamic> payload) {
    _checked.clear();
    _times.clear();

    final items = payload['items'];
    if (items is! Map) return;

    for (final item in HandoverChecklistItem.values) {
      final row = items[item.key];
      if (row is! Map) continue;
      if (row['checked'] == true) _checked.add(item.key);
      final at = row['checked_at']?.toString() ?? '';
      if (at.isNotEmpty) _times[item.key] = at;
    }
  }
}

/// Keeps the rider's handover checklist between visits to the drop-off screen.
///
/// The server record is the source of truth, so the seller and the Station Hub
/// can read it later. The phone also keeps a copy, which means a ticked box is
/// still there when the rider comes back on a weak signal. State is keyed by
/// the assignment and parcel id, so another parcel always starts blank.
class HandoverChecklistStore extends ChangeNotifier {
  HandoverChecklistStore._();

  static final HandoverChecklistStore instance = HandoverChecklistStore._();

  static const String _keyPrefix = 'rider_handover_checklist';

  final Map<String, HandoverChecklistState> _states = {};
  final Set<String> _loaded = {};
  final Set<String> _loading = {};
  final Set<String> _saving = {};

  /// Why the last checklist call failed, or null when it worked.
  String? get error => _error;
  String? _error;

  String _scope = 'rider';

  String keyFor(RiderParcel parcel) => '${parcel.assignment}:${parcel.id}';

  HandoverChecklistState stateFor(RiderParcel parcel) =>
      _states.putIfAbsent(keyFor(parcel), HandoverChecklistState.new);

  bool isLoading(RiderParcel parcel) => _loading.contains(keyFor(parcel));

  bool isSaving(RiderParcel parcel) => _saving.contains(keyFor(parcel));

  bool hasLoaded(RiderParcel parcel) => _loaded.contains(keyFor(parcel));

  /// Reads the checklist for [parcel] from the server, then the phone.
  Future<void> load(RiderParcel parcel) async {
    final key = keyFor(parcel);
    if (_loading.contains(key)) return;

    _scope = RiderSession.instance.id?.toString() ?? 'rider';
    _loading.add(key);
    notifyListeners();

    // Signed out: there is nothing to match on the server, so the phone's own
    // copy is all there is.
    if (!await RiderApi.instance.hasSession()) {
      await _readLocal(parcel);
      _loading.remove(key);
      _loaded.add(key);
      notifyListeners();
      return;
    }

    try {
      final data = await RiderApi.instance.handoverChecklist(parcel.tracking);
      final checklist = data['checklist'];
      if (checklist is Map) {
        final state = stateFor(parcel);
        final local = Set<String>.of(state.checkedKeys);

        state.replaceFrom(checklist);
        state.keepTicked(local);
        await _writeLocal(parcel);
        _error = null;
      }
    } on RiderApiException catch (error) {
      _error = error.message;
      await _readLocal(parcel);
    } catch (_) {
      _error = 'Could not reach your Station Hub to load the checklist.';
      await _readLocal(parcel);
    } finally {
      _loading.remove(key);
      _loaded.add(key);
      notifyListeners();
    }
  }

  /// Ticks or clears one item. The tick shows at once, then the server saves it.
  Future<String?> toggle(RiderParcel parcel, HandoverChecklistItem item) async {
    final key = keyFor(parcel);
    final state = stateFor(parcel);
    final value = !state.isChecked(item);

    state.tick(item, value);
    notifyListeners();
    await _writeLocal(parcel);

    if (!value) state.stamp(item, null);

    _saving.add(key);
    notifyListeners();

    if (!await RiderApi.instance.hasSession()) {
      _saving.remove(key);
      notifyListeners();
      return null;
    }

    try {
      final data = await RiderApi.instance.saveHandoverChecklist(
        trackingNumber: parcel.tracking,
        item: item.key,
        checked: value,
      );
      final checklist = data['checklist'];
      if (checklist is Map) {
        state.replaceFrom(checklist);
        await _writeLocal(parcel);
      }
      _error = null;
      return null;
    } on RiderApiException catch (error) {
      // The tick stays on the phone and is sent again on the next tap, so the
      // rider never loses what they already checked.
      _error = error.message;
      return error.message;
    } catch (_) {
      _error = 'The checklist could not be saved. It is kept on this phone.';
      return _error;
    } finally {
      _saving.remove(key);
      notifyListeners();
    }
  }

  /// Clears everything when the rider signs out.
  void reset() {
    _states.clear();
    _loaded.clear();
    _loading.clear();
    _saving.clear();
    _error = null;
    notifyListeners();
  }

  String _prefKey(RiderParcel parcel) =>
      '$_keyPrefix:$_scope:${parcel.assignment}:${parcel.id}';

  Future<void> _readLocal(RiderParcel parcel) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_prefKey(parcel)) ?? const [];
      final state = stateFor(parcel);
      for (final item in HandoverChecklistItem.values) {
        state.tick(item, stored.contains(item.key));
      }
    } catch (_) {
      // No preferences plugin (e.g. a widget test): the memory state stands.
    }
  }

  Future<void> _writeLocal(RiderParcel parcel) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefKey(parcel),
        stateFor(parcel).checkedKeys.toList(),
      );
    } catch (_) {
      // The ticks still live in memory for this session.
    }
  }
}
