import 'package:flutter/foundation.dart';

import '../api/rider_api.dart';
import 'delivery_seen.dart';
import 'delivery_time.dart';
import 'rider_session.dart';

/// Rider-facing stage of one assigned parcel.
///
/// The server sends this stage for every parcel, so the screens never guess a
/// stage from the clock.
enum RiderStage {
  readyForPickup,
  onTheWayToHub,
  forDelivery,
  onTheWayToBuyer,
  linehaul,
  deliveryFailed,
  delivered,
}

/// The Station Hub a parcel is being handed to.
///
/// Every value comes from the hub row the Station Hub page also shows. A
/// missing value stays empty, and the screen hides the row instead of
/// inventing one.
class RiderHub {
  const RiderHub({
    this.id,
    this.name = '',
    this.address = '',
    this.municipality = '',
    this.phone = '',
    this.manager = '',
    this.status = '',
  });

  final int? id;
  final String name;
  final String address;
  final String municipality;
  final String phone;
  final String manager;

  /// The hub row's own status (`active` / `inactive`).
  final String status;

  bool get hasName => name.trim().isNotEmpty;

  bool get hasPhone => phone.trim().isNotEmpty;

  bool get hasManager => manager.trim().isNotEmpty;

  /// The address to navigate to, falling back to the municipality.
  String get addressLine => address.trim().isNotEmpty
      ? address.trim()
      : municipality.trim();

  /// Only shown when the hub row actually says whether it is open.
  bool get hasStatus => status.trim().isNotEmpty;

  bool get isActive => status.trim().toLowerCase() == 'active';

  static RiderHub? fromJson(dynamic value) {
    if (value is! Map) return null;
    final data = Map<String, dynamic>.from(value);

    final hub = RiderHub(
      id: int.tryParse('${data['id'] ?? ''}'),
      name: data['name']?.toString() ?? '',
      address: data['address']?.toString() ?? '',
      municipality: data['municipality']?.toString() ?? '',
      phone: data['phone']?.toString() ?? '',
      manager: data['manager']?.toString() ?? '',
      status: data['status']?.toString() ?? '',
    );

    return hub.hasName ? hub : null;
  }
}

/// One product line the seller assigned to the order.
class RiderProductLine {
  const RiderProductLine({
    this.name = '',
    this.category = '',
    this.qty = 1,
    this.weightKg,
  });

  final String name;
  final String category;
  final int qty;
  final double? weightKg;

  static RiderProductLine fromJson(Map<String, dynamic> data) {
    final weight = double.tryParse('${data['weight_kg'] ?? ''}');

    return RiderProductLine(
      name: data['name']?.toString() ?? '',
      category: data['category']?.toString() ?? '',
      qty: int.tryParse('${data['qty'] ?? ''}') ?? 1,
      weightKg: weight,
    );
  }
}

/// The product the seller assigned, with every line behind the parcel.
class RiderProduct {
  const RiderProduct({
    required this.name,
    this.category = '',
    this.weightKg,
    this.count = 1,
    this.lines = const [],
  });

  final String name;
  final String category;
  final double? weightKg;

  /// How many distinct product lines the order holds.
  final int count;

  final List<RiderProductLine> lines;

  bool get hasName => name.trim().isNotEmpty;

  /// `+2 more items` for a multi-line order, otherwise null.
  String? get moreLabel {
    final extra = count - 1;
    if (extra <= 0) return null;
    return '+$extra more ${extra == 1 ? 'item' : 'items'}';
  }

  static RiderProduct? fromJson(dynamic value) {
    if (value is! Map) return null;
    final data = Map<String, dynamic>.from(value);

    final weight = double.tryParse('${data['weight_kg'] ?? ''}');
    final lines = (data['items'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((line) => RiderProductLine.fromJson(Map<String, dynamic>.from(line)))
        .toList();

    final product = RiderProduct(
      name: data['name']?.toString() ?? '',
      category: data['category']?.toString() ?? '',
      weightKg: weight,
      count: int.tryParse('${data['count'] ?? ''}') ?? (lines.isEmpty ? 1 : lines.length),
      lines: lines,
    );

    return product.hasName || lines.isNotEmpty ? product : null;
  }
}

/// One parcel assigned to the rider.
class RiderParcel {
  RiderParcel({
    required this.id,
    required this.tracking,
    this.labelCode = '',
    required this.assignment,
    required this.seller,
    required this.sellerAddress,
    required this.buyer,
    required this.address,
    required this.items,
    required this.fee,
    required this.etaLabel,
    required this.stage,
    this.statusName = '',
    this.sellerLatitude,
    this.sellerLongitude,
    this.buyerLatitude,
    this.buyerLongitude,
    this.contact = '',
    this.notes = '',
    this.cashToCollect,
    this.cutoffLabel = '5:00 PM',
    this.deliveredAt,
    this.sentAt,
    this.hub,
    this.product,
    this.codAmount,
    this.statusLabel = '',
    this.buyerEvents = const {},
  });

  final int id;
  final String tracking;

  /// The number printed inside the label's QR code and barcode. It can differ
  /// from [tracking] when the waybill was printed after the parcel row was
  /// opened, so the scanner accepts either.
  final String labelCode;

  /// `pickup`, `delivery` or `linehaul`.
  final String assignment;

  final String seller;
  final String sellerAddress;
  final String buyer;
  final String address;
  final String items;
  final double fee;
  final String etaLabel;
  final String contact;
  final String notes;
  final double? cashToCollect;
  final String cutoffLabel;

  /// The raw status string the server sent (`ready_for_pickup`, `linehaul`, …),
  /// so the route destination reads the backend's own status names.
  final String statusName;

  /// The Station Hub this parcel belongs to, when the payload carries it.
  final RiderHub? hub;

  /// The product the seller assigned, when the order has lines.
  final RiderProduct? product;

  /// Cash still due on the parcel (COD only). Null for a prepaid order.
  final double? codAmount;

  /// The status wording the backend sent for this stage, e.g.
  /// `In Transit to Hub`. Empty on older payloads.
  final String statusLabel;

  /// The real instant of each buyer notification the system sent for this
  /// order, keyed by the notification type (`parcel_picked_up`,
  /// `parcel_at_hub`, `out_for_delivery`, `order_completed`).
  ///
  /// An event that was never sent is simply absent, so the screens can show a
  /// notice or a timeline time only when it really happened.
  final Map<String, DateTime> buyerEvents;

  /// Seller and buyer map coordinates, when the order payload carries them.
  /// Null when it does not, and the rider map geocodes the address instead.
  final double? sellerLatitude;
  final double? sellerLongitude;
  final double? buyerLatitude;
  final double? buyerLongitude;

  RiderStage stage;
  DateTime? deliveredAt;

  /// When the Station Hub sent this parcel to the rider, as a real instant.
  ///
  /// The rider API reports this for pickups and linehaul transfers through
  /// `eta_label` ("Assigned 2:15 PM"); newer payloads can also carry
  /// `assigned_at` or `created_at` directly. Null when the hub sends neither.
  DateTime? sentAt;

  bool get isCod => cashToCollect != null;

  /// When the buyer was told the parcel left the seller's hands.
  DateTime? get pickedUpAt => buyerEvents['parcel_picked_up'];

  /// When the buyer was told the parcel reached the station hub.
  DateTime? get atHubAt => buyerEvents['parcel_at_hub'];

  /// When the buyer was told the parcel is out for delivery. Null when the
  /// system never sent that notice for this parcel.
  DateTime? get outForDeliveryAt => buyerEvents['out_for_delivery'];

  /// When the buyer was told the parcel was handed over.
  DateTime? get completedAt => buyerEvents['order_completed'];

  String get addressLine => address;

  /// Freshly sent to the rider and not started yet.
  ///
  /// These are the existing assignment stages: a pickup waiting for the seller
  /// (`ready_for_pickup`), a delivery still `assigned` (`for_delivery`) and a
  /// linehaul transfer still `assigned` (`linehaul`).
  bool get isNewAssignment =>
      stage == RiderStage.readyForPickup ||
      stage == RiderStage.forDelivery ||
      stage == RiderStage.linehaul;
}

/// One line in the rider's notification feed.
class RiderNotice {
  RiderNotice({
    required this.id,
    required this.title,
    required this.message,
    required this.timeAgo,
    this.read = false,
  });

  final int id;
  final String title;
  final String message;
  final String timeAgo;
  bool read;
}

/// A completed parcel that was credited to the rider.
class RiderEarning {
  const RiderEarning({
    required this.order,
    required this.hub,
    required this.amount,
    required this.date,
  });

  final String order;
  final String hub;
  final double amount;
  final String date;
}

/// COD cash the rider collected and has not handed over yet.
class CodCollection {
  const CodCollection({
    required this.order,
    required this.amount,
    required this.date,
    required this.status,
  });

  final String order;
  final double amount;
  final String date;
  final String status;
}

/// A declared hand-in that the Station Hub has not confirmed yet.
class PendingRemittance {
  const PendingRemittance({
    required this.reference,
    required this.amount,
    required this.parcels,
    required this.submittedAt,
  });

  final String reference;
  final double amount;
  final int parcels;
  final String submittedAt;
}

/// Everything the rider screens show, loaded from the rider's Station Hub.
///
/// Parcels, scans, delivery proofs, earnings and notifications all go through
/// [RiderApi]; the store only keeps the last server answer so every tab reads
/// the same thing without another round trip.
class RiderWorkStore extends ChangeNotifier {
  RiderWorkStore._();

  static final RiderWorkStore instance = RiderWorkStore._();

  final List<RiderParcel> _parcels = [];
  final List<RiderNotice> _notices = [];
  final List<RiderEarning> _earnings = [];
  final List<CodCollection> _collections = [];

  final _seen = DeliverySeenStore.instance;

  bool _loadingParcels = false;
  bool _loadedParcels = false;
  String? _parcelError;

  bool _loadingEarnings = false;
  bool _loadedEarnings = false;
  String? _earningsError;

  double _accruedTotal = 0;
  double _cashOnHand = 0;
  PendingRemittance? _pendingRemittance;
  bool _remitting = false;

  List<RiderParcel> get parcels => List.unmodifiable(_parcels);
  List<RiderNotice> get notices => List.unmodifiable(_notices);
  List<RiderEarning> get earnings => List.unmodifiable(_earnings);
  List<CodCollection> get collections => List.unmodifiable(_collections);

  /// True while the parcel list is being fetched.
  bool get isLoading => _loadingParcels;

  /// True once the parcel list has been fetched at least once.
  bool get hasLoaded => _loadedParcels;

  /// Why the last parcel fetch failed, or null when it worked.
  String? get error => _parcelError;

  /// True while the earnings are being fetched.
  bool get isEarningsLoading => _loadingEarnings;

  /// True once the earnings have been fetched at least once.
  bool get hasLoadedEarnings => _loadedEarnings;

  /// Why the last earnings fetch failed, or null when it worked.
  String? get earningsError => _earningsError;

  int get unreadCount => _notices.where((notice) => !notice.read).length;

  /// Freshly assigned parcels that the rider has not opened on this device.
  bool isUnseen(RiderParcel parcel) =>
      parcel.isNewAssignment &&
      !_seen.isSeen(_seen.keyFor(parcel.assignment, parcel.id));

  /// Records that the rider opened the parcel, so its "New" tag disappears.
  Future<void> markParcelSeen(RiderParcel parcel) async {
    if (!parcel.isNewAssignment) return;
    await _seen.markSeen(_seen.keyFor(parcel.assignment, parcel.id));
    notifyListeners();
  }

  double get accruedTotal => _accruedTotal;

  double get cashOnHand => _cashOnHand;

  /// The hand-in already declared and still waiting for the hub.
  PendingRemittance? get pendingRemittance => _pendingRemittance;

  /// True while a hand-in is being declared to the Station Hub.
  bool get isRemitting => _remitting;

  int get pickupCount => _parcels
      .where((parcel) => parcel.stage == RiderStage.readyForPickup)
      .length;

  int get onTheWayCount => _parcels
      .where(
        (parcel) =>
            parcel.stage == RiderStage.onTheWayToHub ||
            parcel.stage == RiderStage.onTheWayToBuyer,
      )
      .length;

  int get deliveryCount =>
      _parcels.where((parcel) => parcel.stage == RiderStage.forDelivery).length;

  int get linehaulCount =>
      _parcels.where((parcel) => parcel.stage == RiderStage.linehaul).length;

  int get failedCount => _parcels
      .where((parcel) => parcel.stage == RiderStage.deliveryFailed)
      .length;

  RiderParcel? find(String tracking) {
    for (final parcel in _parcels) {
      if (parcel.tracking == tracking) return parcel;
    }
    return null;
  }

  /// Reloads everything the dashboard shows.
  Future<void> refresh() async {
    await Future.wait([refreshParcels(), refreshEarnings()]);
    await refreshNotifications();
  }

  /// The Parcels tab's own fetch: assigned pickups, deliveries and transfers.
  Future<void> refreshParcels() async {
    if (_loadingParcels) return;

    _loadingParcels = true;
    _parcelError = null;
    notifyListeners();

    try {
      await _seen.load(
        riderScope: RiderSession.instance.id?.toString() ?? 'rider',
      );
      final data = await RiderApi.instance.parcels();
      _applyAssignments(data);
      _loadedParcels = true;
    } on RiderApiException catch (error) {
      _parcelError = error.message;
    } catch (_) {
      _parcelError =
          'Could not reach your Station Hub. Check your connection and retry.';
    } finally {
      _loadingParcels = false;
      notifyListeners();
    }
  }

  /// The Earnings tab's own fetch: credits and the COD cash still held.
  Future<void> refreshEarnings() async {
    if (_loadingEarnings) return;

    _loadingEarnings = true;
    _earningsError = null;
    notifyListeners();

    try {
      final data = await RiderApi.instance.earnings();
      _applyEarnings(data);
      _loadedEarnings = true;
    } on RiderApiException catch (error) {
      _earningsError = error.message;
    } catch (_) {
      _earningsError =
          'Could not reach your Station Hub. Check your connection and retry.';
    } finally {
      _loadingEarnings = false;
      notifyListeners();
    }
  }

  /// Declares the COD cash on hand to the Station Hub, then reloads earnings so
  /// the cash card switches to the pending hand-in.
  Future<String> remitCash() async {
    if (_remitting) return '';

    _remitting = true;
    notifyListeners();

    try {
      final result = await RiderApi.instance.remitCash();
      await refreshEarnings();
      return result['message']?.toString() ??
          'Hand-in declared. Your Station Hub will confirm the cash.';
    } finally {
      _remitting = false;
      notifyListeners();
    }
  }

  /// Alerts are secondary: a hiccup there must not blank out the parcel list.
  Future<void> refreshNotifications() async {
    try {
      _applyNotifications(await RiderApi.instance.notifications());
      notifyListeners();
    } catch (_) {
      // The next refresh retries them.
    }
  }

  /// Moves the parcel to the stage the scan confirmed.
  ///
  /// A delivery scan is completed with the handover photo and, for COD
  /// parcels, the exact cash the rider collected.
  Future<void> completeScan(
    RiderParcel parcel,
    String scanType, {
    String? recipientName,
    String? photoPath,
    double? cashCollected,
  }) async {
    if (scanType == 'delivered') {
      if (recipientName == null ||
          recipientName.trim().isEmpty ||
          photoPath == null ||
          photoPath.isEmpty) {
        throw const RiderApiException(
          'Add the proof of delivery before scanning this parcel.',
        );
      }

      await RiderApi.instance.submitProof(
        deliveryId: parcel.id,
        recipientName: recipientName,
        photoPath: photoPath,
        cashCollected: cashCollected,
      );
    } else {
      await RiderApi.instance.scan(
        trackingNumber: parcel.tracking,
        scanType: scanType,
        scanKey:
            '${parcel.assignment}:${parcel.id}:$scanType:'
            '${DateTime.now().millisecondsSinceEpoch}',
      );
    }

    await refresh();
  }

  /// Reports a failed delivery. The Station Hub sees it as a parcel exception.
  Future<void> markFailed(RiderParcel parcel, String reason) async {
    await RiderApi.instance.reportFailure(parcel.id, reason);
    await refresh();
  }

  /// Books the next delivery attempt after a failed one.
  Future<void> reschedule(RiderParcel parcel) async {
    await RiderApi.instance.rescheduleDelivery(parcel.id);
    await refresh();
  }

  Future<void> markNoticeRead(RiderNotice notice) async {
    if (notice.read) return;
    notice.read = true;
    notifyListeners();

    try {
      await RiderApi.instance.markNotificationRead(notice.id);
    } catch (_) {
      // The next refresh restores the server's read state.
    }
  }

  Future<void> markAllNoticesRead() async {
    var changed = false;
    for (final notice in _notices) {
      if (!notice.read) {
        notice.read = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();

    try {
      await RiderApi.instance.markAllNotificationsRead();
    } catch (_) {
      // The next refresh restores the server's read state.
    }
  }

  /// Clears everything when the rider signs out.
  void reset() {
    _parcels.clear();
    _notices.clear();
    _earnings.clear();
    _collections.clear();

    _accruedTotal = 0;
    _cashOnHand = 0;
    _pendingRemittance = null;
    _remitting = false;
    _parcelError = null;
    _earningsError = null;
    _loadedParcels = false;
    _loadedEarnings = false;
    _loadingParcels = false;
    _loadingEarnings = false;
    notifyListeners();
  }

  void _applyAssignments(Map<String, dynamic> data) {
    final rows = (data['assignments'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row));

    _parcels
      ..clear()
      ..addAll(rows.map(parcelFromAssignment));
  }

  void _applyEarnings(Map<String, dynamic> data) {
    final summary = data['summary'] is Map
        ? Map<String, dynamic>.from(data['summary'] as Map)
        : <String, dynamic>{};

    _accruedTotal = _money(summary['accrued_total']);
    _cashOnHand = _money(summary['cash_on_hand']);

    final pending = summary['pending_remittance'];
    _pendingRemittance = pending is Map
        ? PendingRemittance(
            reference: pending['reference']?.toString() ?? '',
            amount: _money(pending['amount']),
            parcels: int.tryParse('${pending['parcels'] ?? ''}') ?? 0,
            submittedAt: pending['submitted_at']?.toString() ?? '',
          )
        : null;

    _earnings
      ..clear()
      ..addAll(
        (data['earnings'] as List<dynamic>? ?? []).whereType<Map>().map(
          (row) => RiderEarning(
            order: row['order']?.toString() ?? '',
            hub: row['hub']?.toString() ?? '',
            amount: _money(row['amount']),
            date: row['date']?.toString() ?? '',
          ),
        ),
      );

    _collections
      ..clear()
      ..addAll(
        (data['collections'] as List<dynamic>? ?? []).whereType<Map>().map(
          (row) => CodCollection(
            order: row['order']?.toString() ?? '',
            amount: _money(row['amount']),
            date: row['date']?.toString() ?? '',
            status: row['status']?.toString() ?? 'Still with you',
          ),
        ),
      );
  }

  void _applyNotifications(Map<String, dynamic> data) {
    _notices
      ..clear()
      ..addAll(
        (data['notifications'] as List<dynamic>? ?? []).whereType<Map>().map(
          (row) => RiderNotice(
            id: int.tryParse('${row['id'] ?? ''}') ?? 0,
            title: row['title']?.toString() ?? 'Parcel update',
            message: row['message']?.toString() ?? '',
            timeAgo: row['time_ago']?.toString() ?? 'Just now',
            read: row['read'] == true,
          ),
        ),
      );
  }

  /// Reads one assignment row from `GET /api/rider/parcels`.
  ///
  /// Public so the parcel payload can be checked from a test without a server
  /// round trip; the screens always come through [refreshParcels].
  static RiderParcel parcelFromAssignment(Map<String, dynamic> row) {
    final cash = row['cash_to_collect'];

    return RiderParcel(
      id: int.tryParse('${row['id'] ?? ''}') ?? 0,
      tracking: row['tracking']?.toString() ?? '',
      labelCode: row['label_code']?.toString() ?? '',
      assignment: row['assignment']?.toString() ?? 'delivery',
      seller: row['seller']?.toString() ?? '',
      sellerAddress: row['seller_address']?.toString() ?? '',
      buyer: row['buyer']?.toString() ?? '',
      address: row['address']?.toString() ?? '',
      items: row['items']?.toString() ?? '',
      fee: _money(row['fee']),
      etaLabel: row['eta_label']?.toString() ?? '',
      contact: row['contact']?.toString() ?? '',
      notes: row['notes']?.toString() ?? '',
      cashToCollect: cash == null ? null : _money(cash),
      cutoffLabel: row['cutoff_label']?.toString() ?? '5:00 PM',
      stage: _stageFrom(row['stage']?.toString()),
      statusName: row['stage']?.toString() ?? '',
      sellerLatitude: _latitude(row['seller_latitude']),
      sellerLongitude: _longitude(row['seller_longitude']),
      buyerLatitude: _latitude(row['buyer_latitude']),
      buyerLongitude: _longitude(row['buyer_longitude']),
      deliveredAt: DateTime.tryParse(row['delivered_at']?.toString() ?? ''),
      sentAt: _sentAtFrom(row),
      hub: RiderHub.fromJson(row['hub']),
      product: RiderProduct.fromJson(row['product']),
      codAmount: row['cod_amount'] == null ? null : _money(row['cod_amount']),
      statusLabel: row['status_label']?.toString() ?? '',
      buyerEvents: _buyerEventsFrom(row['buyer_notifications']),
    );
  }

  /// Reads the real notification instants, ignoring any value that is not a
  /// timestamp so a bad field never becomes a made-up time on screen.
  static Map<String, DateTime> _buyerEventsFrom(dynamic value) {
    if (value is! Map) return const {};

    final events = <String, DateTime>{};
    value.forEach((key, raw) {
      final parsed = DateTime.tryParse(raw?.toString() ?? '');
      if (parsed != null) events[key.toString()] = parsed.toUtc();
    });

    return events;
  }

  /// The real time the parcel reached the rider, or null when the existing
  /// payload has no timestamp for it.
  static DateTime? _sentAtFrom(Map<String, dynamic> row) {
    final raw = row['assigned_at'] ?? row['created_at'];
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    if (parsed != null) return parsed.toUtc();
    return parseAssignedLabel(row['eta_label']?.toString());
  }

  static RiderStage _stageFrom(String? value) => switch (value) {
    'ready_for_pickup' => RiderStage.readyForPickup,
    'on_the_way_to_hub' => RiderStage.onTheWayToHub,
    'for_delivery' => RiderStage.forDelivery,
    'on_the_way_to_buyer' => RiderStage.onTheWayToBuyer,
    'linehaul' => RiderStage.linehaul,
    'delivery_failed' => RiderStage.deliveryFailed,
    _ => RiderStage.delivered,
  };

  static double _money(dynamic value) =>
      double.tryParse(value?.toString() ?? '') ?? 0;

  /// Latitude sent with the order, ignored when it is out of range so a bad
  /// value never places a pin in the sea.
  static double? _latitude(dynamic value) {
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed == null || parsed < -90 || parsed > 90) return null;
    return parsed;
  }

  static double? _longitude(dynamic value) {
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed == null || parsed < -180 || parsed > 180) return null;
    return parsed;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stage helpers shared by Home, Parcels and the parcel detail screen
// ─────────────────────────────────────────────────────────────────────────────

/// Newest assignment first; a shared timestamp falls back to the higher id so
/// the order never jumps between refreshes.
int compareNewDeliveries(RiderParcel a, RiderParcel b) {
  final aTime = a.sentAt;
  final bTime = b.sentAt;

  if (aTime != null && bTime != null) {
    final byTime = bTime.compareTo(aTime);
    if (byTime != 0) return byTime;
  } else if (aTime != null) {
    return -1;
  } else if (bTime != null) {
    return 1;
  }

  return b.id.compareTo(a.id);
}

/// Copies the list and puts the newest unstarted assignment on top.
List<RiderParcel> sortNewDeliveries(Iterable<RiderParcel> parcels) =>
    [...parcels]..sort(compareNewDeliveries);

String riderStageBadge(RiderStage stage) => switch (stage) {
  RiderStage.readyForPickup => 'For pickup',
  RiderStage.onTheWayToHub => 'Waiting for hub',
  RiderStage.forDelivery => 'For delivery',
  RiderStage.onTheWayToBuyer => 'On the way',
  RiderStage.linehaul => 'Linehaul',
  RiderStage.deliveryFailed => 'Failed',
  RiderStage.delivered => 'Delivered',
};

String riderStageTitle(RiderParcel parcel) => switch (parcel.stage) {
  RiderStage.readyForPickup => 'Pick up from ${parcel.seller}',
  RiderStage.onTheWayToHub =>
    'Waiting for ${parcel.hub?.name ?? 'the station hub'}',
  RiderStage.forDelivery => 'Deliver to ${parcel.buyer}',
  RiderStage.onTheWayToBuyer => 'On the way to ${parcel.buyer}',
  RiderStage.linehaul => 'Truck linehaul',
  RiderStage.deliveryFailed => 'Delivery failed',
  RiderStage.delivered => 'Delivered',
};

String riderStageSubtitle(RiderParcel parcel) => switch (parcel.stage) {
  RiderStage.readyForPickup => parcel.sellerAddress,
  RiderStage.onTheWayToHub =>
    'Hand the parcel over. The station hub scans it and your drop-off is complete.',
  RiderStage.forDelivery || RiderStage.onTheWayToBuyer => parcel.address,
  RiderStage.linehaul => 'Next checkpoint: ${parcel.address}',
  RiderStage.deliveryFailed =>
    'The ${parcel.cutoffLabel} delivery window closed. Reschedule to try again.',
  RiderStage.delivered => 'Handed to ${parcel.buyer}.',
};

String riderAssignmentLabel(RiderParcel parcel) => switch (parcel.assignment) {
  'pickup' => 'Pickup',
  'linehaul' => 'Truck linehaul',
  _ => 'Delivery',
};

/// The scan the next stage needs, or null when nothing is due.
String? riderScanTypeFor(RiderParcel parcel) {
  if (parcel.assignment == 'linehaul') {
    return parcel.stage == RiderStage.linehaul ? 'hub_arrival' : null;
  }
  if (parcel.assignment == 'pickup') {
    if (parcel.stage == RiderStage.readyForPickup) return 'pickup';
    if (parcel.stage == RiderStage.onTheWayToHub) return 'origin_arrival';
    return null;
  }
  if (parcel.stage == RiderStage.forDelivery) return 'out_for_delivery';
  if (parcel.stage == RiderStage.onTheWayToBuyer) return 'delivered';
  return null;
}

String riderScanLabelFor(String type) => switch (type) {
  'pickup' => 'Scan Barcode & Confirm Pickup',
  'origin_arrival' => 'Scan at the hub',
  'delivered' => 'Scan after handing over parcel',
  'hub_arrival' => 'Scan checkpoint',
  _ => 'Scan out for delivery',
};
