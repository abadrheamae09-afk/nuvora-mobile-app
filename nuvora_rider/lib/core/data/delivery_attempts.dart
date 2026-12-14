import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'delivery_time.dart';
import 'rider_work.dart';

/// The delivery-attempt rules, in one place.
///
/// Change [maxAttempts] here and the whole app follows: the badge, the dots,
/// the checklist gate and the "return to seller" result all read this value.
abstract final class DeliveryAttemptRules {
  /// A parcel may be attempted at most this many times, never one more.
  static const int maxAttempts = 3;

  /// The rider must stay at the address at least this long before a failed
  /// attempt can be submitted.
  static const Duration minimumWait = Duration(minutes: 5);

  /// Auto-checks "Arrived at the delivery address" when the rider is this
  /// close to the buyer pin.
  static const double arrivalRadiusMeters = 100;

  /// The failed-attempt reasons the rider can pick from.
  static const List<String> reasons = [
    'Buyer not home or no answer',
    'Buyer unreachable (phone off)',
    'Wrong or incomplete address',
    'Buyer asked to reschedule',
    refusedByBuyer,
    'Location inaccessible or unsafe',
  ];

  /// A refusal ends the run immediately, whatever attempt number it happens on.
  static const String refusedByBuyer = 'Refused by buyer';

  /// The next attempt is always booked for the following day.
  static const int daysBetweenAttempts = 1;
}

/// The status names the rider API really uses.
///
/// The app's `stage` field and the StationDelivery rows behind it are both
/// listed, so nothing here invents a status the backend does not have.
abstract final class DeliveryAttemptStatuses {
  /// Rider app `stage` values (`GET /api/rider/parcels`).
  static const String forDelivery = 'for_delivery';
  static const String outForDelivery = 'on_the_way_to_buyer';
  static const String failed = 'delivery_failed';
  static const String delivered = 'delivered';

  /// StationDelivery status values in the backend database.
  static const String backendAssigned = 'assigned';
  static const String backendOutForDelivery = 'out_for_delivery';
  static const String backendFailed = 'failed';
  static const String backendDelivered = 'delivered';
}

/// One failed attempt, saved as it was submitted.
@immutable
class DeliveryAttemptRecord {
  const DeliveryAttemptRecord({
    required this.number,
    required this.at,
    required this.reason,
    this.note = '',
    this.photoPath = '',
    this.latitude,
    this.longitude,
    this.arrived = false,
    this.called = false,
    this.messaged = false,
    this.waited = false,
    this.waitedSeconds = 0,
  });

  /// 1, 2 or 3.
  final int number;

  /// When the rider submitted it.
  final DateTime at;

  final String reason;
  final String note;
  final String photoPath;
  final double? latitude;
  final double? longitude;

  // The checklist as it stood at submit time.
  final bool arrived;
  final bool called;
  final bool messaged;
  final bool waited;
  final int waitedSeconds;

  bool get isRefusal => reason == DeliveryAttemptRules.refusedByBuyer;

  /// `13 Nov 2026 · 2:15 PM` in Philippine time.
  String get dateLabel =>
      '${phDateLabel(at)} · ${phTimeLabel(at)}';

  Map<String, dynamic> toJson() => {
    'number': number,
    'at': at.toUtc().toIso8601String(),
    'reason': reason,
    'note': note,
    'photo': photoPath,
    'lat': latitude,
    'lng': longitude,
    'arrived': arrived,
    'called': called,
    'messaged': messaged,
    'waited': waited,
    'waited_seconds': waitedSeconds,
  };

  static DeliveryAttemptRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final data = Map<String, dynamic>.from(raw);
    final at = DateTime.tryParse(data['at']?.toString() ?? '');
    if (at == null) return null;

    return DeliveryAttemptRecord(
      number: int.tryParse('${data['number'] ?? ''}') ?? 1,
      at: at,
      reason: data['reason']?.toString() ?? '',
      note: data['note']?.toString() ?? '',
      photoPath: data['photo']?.toString() ?? '',
      latitude: double.tryParse('${data['lat'] ?? ''}'),
      longitude: double.tryParse('${data['lng'] ?? ''}'),
      arrived: data['arrived'] == true,
      called: data['called'] == true,
      messaged: data['messaged'] == true,
      waited: data['waited'] == true,
      waitedSeconds: int.tryParse('${data['waited_seconds'] ?? ''}') ?? 0,
    );
  }
}

/// Everything saved for one parcel: its failed attempts and how the run ended.
@immutable
class DeliveryAttemptLedger {
  const DeliveryAttemptLedger({
    this.records = const [],
    this.deliveredAttempt,
    this.returnedToSeller = false,
    this.refused = false,
  });

  final List<DeliveryAttemptRecord> records;

  /// Which attempt delivered the parcel, when it was delivered.
  final int? deliveredAttempt;

  /// True once the rider has confirmed the parcel went back to the seller.
  final bool returnedToSeller;

  /// True when the buyer refused the parcel (ends the run immediately).
  final bool refused;

  DeliveryAttemptLedger copyWith({
    List<DeliveryAttemptRecord>? records,
    int? deliveredAttempt,
    bool? returnedToSeller,
    bool? refused,
  }) => DeliveryAttemptLedger(
    records: records ?? this.records,
    deliveredAttempt: deliveredAttempt ?? this.deliveredAttempt,
    returnedToSeller: returnedToSeller ?? this.returnedToSeller,
    refused: refused ?? this.refused,
  );

  Map<String, dynamic> toJson() => {
    'records': [for (final record in records) record.toJson()],
    'delivered_attempt': deliveredAttempt,
    'returned_to_seller': returnedToSeller,
    'refused': refused,
  };

  static DeliveryAttemptLedger fromJson(Object? raw) {
    if (raw is! Map) return const DeliveryAttemptLedger();
    final data = Map<String, dynamic>.from(raw);

    final records = <DeliveryAttemptRecord>[];
    final rows = data['records'];
    if (rows is List) {
      for (final row in rows) {
        final record = DeliveryAttemptRecord.fromJson(row);
        if (record != null) records.add(record);
      }
    }
    records.sort((a, b) => a.number.compareTo(b.number));

    return DeliveryAttemptLedger(
      records: records,
      deliveredAttempt: int.tryParse('${data['delivered_attempt'] ?? ''}'),
      returnedToSeller: data['returned_to_seller'] == true,
      refused: data['refused'] == true,
    );
  }
}

/// What the screens read for one parcel: how many attempts are used, whether
/// the parcel is locked, and the labels to show.
///
/// This is the single helper the UI is allowed to ask — see
/// [getAttemptState].
@immutable
class DeliveryAttemptState {
  const DeliveryAttemptState({
    required this.used,
    required this.deliveredAttempt,
    required this.returnedToSeller,
    required this.refused,
    required this.records,
    required this.locked,
    required this.attemptedToday,
    this.lastAttemptAt,
    this.nextAttemptDate,
  });

  /// Used attempts: 0 means "Not yet attempted".
  final int used;

  final int? deliveredAttempt;
  final bool returnedToSeller;
  final bool refused;
  final List<DeliveryAttemptRecord> records;

  /// True when no further attempt may be made (3 used, refused, or already
  /// returned to the seller).
  final bool locked;

  /// True when an attempt was already submitted today, so a second one on the
  /// same date is blocked.
  final bool attemptedToday;

  final DateTime? lastAttemptAt;

  /// The day the next attempt is booked for, in Philippine time.
  final DateTime? nextAttemptDate;

  static const int max = DeliveryAttemptRules.maxAttempts;

  bool get delivered => deliveredAttempt != null;

  bool get notAttempted => used == 0 && !delivered;

  int get remaining => max - used;

  /// The attempt the rider would submit next (1-based, capped at [max]).
  int get nextNumber => used >= max ? max : used + 1;

  /// True before the 3rd and last attempt, so the warning banner can show.
  bool get isFinalAttempt => !locked && !delivered && used == max - 1;

  /// True when the rider may open the failed-attempt checklist now.
  bool get canAttemptNow => !locked && !delivered && !attemptedToday;

  /// `Not yet attempted`, `Attempt 2 of 3`, `Return to seller` or
  /// `Delivered on attempt 2`.
  String get progressLabel {
    if (delivered) return 'Delivered on attempt ${deliveredAttempt ?? 1}';
    if (refused) return 'Return to seller';
    if (returnedToSeller) return 'Returned to seller';
    if (used >= max) return 'Return to seller';
    if (used == 0) return 'Not yet attempted';
    return 'Attempt $used of $max';
  }

  /// `Attempt 1 of 3 failed`, shown after a failed submit.
  String get failedLabel => 'Attempt $used of $max failed';

  /// The friendly reason the next attempt is blocked, or null when it is open.
  String? get blockedMessage {
    if (delivered) {
      return 'This parcel was already delivered on attempt '
          '${deliveredAttempt ?? 1}.';
    }
    if (refused) {
      return 'The buyer refused this parcel. It is going back to the seller.';
    }
    if (returnedToSeller) return 'This parcel was already returned to the seller.';
    if (used >= max) {
      return 'This parcel failed all $max attempts and is going back to the '
          'seller.';
    }
    if (attemptedToday) {
      final next = nextAttemptDate;
      return 'You already used today\'s attempt for this parcel. The next '
          'attempt is ${next == null ? 'tomorrow' : phDateLabel(next)}.';
    }
    return null;
  }

  /// Rows for the attempt history: newest attempt last.
  List<DeliveryAttemptRecord> get history => List.unmodifiable(records);
}

/// The attempt state of one parcel, from the attempt store and the parcel's
/// own stage.
///
/// Every screen uses this helper, so the max attempts and the status names
/// only ever have to be changed in [DeliveryAttemptRules].
DeliveryAttemptState getAttemptState(RiderParcel order) =>
    DeliveryAttemptStore.instance.stateFor(order);

/// Keeps each parcel's failed attempts on the phone.
///
/// The backend has no attempt table and nothing in it may be changed, so the
/// attempt ledger is device state, scoped to the signed-in rider — the same way
/// the seen-parcel store remembers new assignments. Status changes, buyer
/// notifications and the next-day reschedule all still go through the existing
/// rider API.
class DeliveryAttemptStore extends ChangeNotifier {
  DeliveryAttemptStore._();

  static final DeliveryAttemptStore instance = DeliveryAttemptStore._();

  static const String _key = 'rider_delivery_attempts';

  final Map<String, DeliveryAttemptLedger> _ledgers = {};
  String _scope = 'rider';
  bool _loaded = false;

  bool get loaded => _loaded;

  String scopeFor(String? riderScope) {
    final scope = (riderScope ?? 'rider').trim();
    return scope.isEmpty ? 'rider' : scope;
  }

  String keyFor(RiderParcel parcel) => '${parcel.assignment}:${parcel.id}';

  DeliveryAttemptLedger ledgerFor(RiderParcel parcel) =>
      _ledgers[keyFor(parcel)] ?? const DeliveryAttemptLedger();

  DeliveryAttemptState stateFor(RiderParcel parcel) {
    final ledger = ledgerFor(parcel);
    final now = DateTime.now();
    final used = ledger.records.length;
    final last = ledger.records.isEmpty ? null : ledger.records.last.at;

    final deliveredAttempt = ledger.deliveredAttempt ??
        (parcel.stage == RiderStage.delivered
            ? (used == 0 ? 1 : used + 1)
            : null);

    final attemptedToday = last != null && _samePhDay(last, now);
    final refused =
        ledger.refused || ledger.records.any((record) => record.isRefusal);

    return DeliveryAttemptState(
      used: used,
      deliveredAttempt: deliveredAttempt,
      returnedToSeller: ledger.returnedToSeller,
      refused: refused,
      records: List.unmodifiable(ledger.records),
      locked: deliveredAttempt == null &&
          (used >= DeliveryAttemptRules.maxAttempts ||
              refused ||
              ledger.returnedToSeller),
      attemptedToday: attemptedToday,
      lastAttemptAt: last,
      nextAttemptDate: last == null ? null : _nextPhDate(last),
    );
  }

  /// Loads the ledger for this rider. Safe to call on every refresh.
  Future<void> load({String? riderScope}) async {
    final scope = scopeFor(riderScope);
    if (_loaded && scope == _scope) return;

    _scope = scope;
    _ledgers.clear();

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_key:$_scope');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            _ledgers['$key'] = DeliveryAttemptLedger.fromJson(value);
          });
        }
      }
    } catch (_) {
      // No preferences plugin (e.g. a widget test): start empty.
    }

    _loaded = true;
    notifyListeners();
  }

  /// Saves one failed attempt and returns the parcel's new state.
  Future<DeliveryAttemptState> recordAttempt(
    RiderParcel parcel,
    DeliveryAttemptRecord record,
  ) async {
    final current = ledgerFor(parcel);
    final next = current.copyWith(
      records: [...current.records, record],
      refused: current.refused || record.isRefusal,
    );

    _ledgers[keyFor(parcel)] = next;
    await _save();
    notifyListeners();
    return stateFor(parcel);
  }

  /// Remembers which attempt delivered the parcel, so the order can say
  /// "Delivered on attempt 2".
  Future<void> recordDelivered(RiderParcel parcel) async {
    final current = ledgerFor(parcel);
    if (current.deliveredAttempt != null) return;

    _ledgers[keyFor(parcel)] = current.copyWith(
      deliveredAttempt: current.records.isEmpty
          ? 1
          : current.records.length + 1,
    );
    await _save();
    notifyListeners();
  }

  /// The rider confirmed the parcel goes back to the seller.
  Future<void> markReturnedToSeller(RiderParcel parcel) async {
    final current = ledgerFor(parcel);
    if (current.returnedToSeller) return;

    _ledgers[keyFor(parcel)] = current.copyWith(returnedToSeller: true);
    await _save();
    notifyListeners();
  }

  /// Drops the newest attempt when it could not be saved after all, so a retry
  /// never counts twice.
  Future<void> discardLastAttempt(RiderParcel parcel) async {
    final current = ledgerFor(parcel);
    if (current.records.isEmpty) return;

    final records = [...current.records]..removeLast();
    _ledgers[keyFor(parcel)] = current.copyWith(
      records: records,
      refused: records.any((record) => record.isRefusal),
    );
    await _save();
    notifyListeners();
  }

  /// Copies the attempt photo out of the picker's cache into app storage, so
  /// the attempt history still shows it after the phone cleans its cache.
  Future<String> persistPhoto({
    required String sourcePath,
    required RiderParcel parcel,
  }) async {
    if (sourcePath.isEmpty) return sourcePath;

    try {
      final base = await getApplicationSupportDirectory();
      final folder = Directory('${base.path}/delivery_attempts');
      await folder.create(recursive: true);

      final extension = _extensionOf(sourcePath);
      final name =
          '${keyFor(parcel).replaceAll(':', '_')}_'
          '${DateTime.now().millisecondsSinceEpoch}$extension';
      final copy = await File(sourcePath).copy('${folder.path}/$name');
      return copy.path;
    } catch (_) {
      // Keep the picker's path; the photo is still shown this session.
      return sourcePath;
    }
  }

  /// Clears everything when the rider signs out.
  void reset() {
    _ledgers.clear();
    _loaded = false;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_key:$_scope',
        jsonEncode({
          for (final entry in _ledgers.entries) entry.key: entry.value.toJson(),
        }),
      );
    } catch (_) {
      // The attempt still lives in memory for this session.
    }
  }

  static String _extensionOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || path.length - dot > 6) return '.jpg';
    return path.substring(dot);
  }
}

/// The Philippine calendar day of [instant], as a plain UTC-flagged date.
DateTime phDateOnly(DateTime instant) {
  final ph = toPhilippineTime(instant);
  return DateTime.utc(ph.year, ph.month, ph.day);
}

bool _samePhDay(DateTime a, DateTime b) => phDateOnly(a) == phDateOnly(b);

/// The day after [instant] in Philippine time.
DateTime _nextPhDate(DateTime instant) {
  final day = phDateOnly(instant);
  return DateTime.utc(
    day.year,
    day.month,
    day.day + DeliveryAttemptRules.daysBetweenAttempts,
  );
}

const _phMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `13 Nov 2026` for a Philippine date.
String phDateLabel(DateTime date) {
  final ph = date.isUtc ? date : toPhilippineTime(date);
  return '${ph.day} ${_phMonths[ph.month - 1]} ${ph.year}';
}
