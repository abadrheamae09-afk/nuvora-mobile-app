import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/rider_api.dart';
import '../../core/data/buyer_contact.dart';
import '../../core/data/delivery_attempts.dart';
import '../../core/data/delivery_handover.dart';
import '../../core/data/phone_launcher.dart';
import '../../core/data/rider_session.dart';
import '../../core/data/rider_work.dart';
import '../../core/maps/live_location.dart';
import '../../core/maps/route_service.dart';
import '../../core/maps/navigation_launcher.dart';
import '../../core/maps/place_geocoder.dart';
import '../../core/maps/route_plan.dart';
import '../scanner/parcel_scanner_screen.dart';
import 'delivery_attempt_widgets.dart';
import 'failed_attempt_sheet.dart';
import 'delivery_handover_screen.dart';
import 'hub_dropoff_screen.dart';
import 'out_for_delivery_screen.dart';
import 'route_map_screen.dart';

const double _radius = 16;

/// Colours taken from the redesign (stitch_mobile_app_redesign).
class _Palette {
  static const forest = Color(0xFF143224);
  static const forestEnd = Color(0xFF0B2619);
  static const forestDeep = Color(0xFF001D10);
  static const secondary = Color(0xFF006C49);
  static const mint = Color(0xFF6FFBBE);
  static const mintInk = Color(0xFF005236);
  static const background = Color(0xFFF3FCF5);
  static const surfaceLow = Color(0xFFEDF6EF);
  static const surface = Color(0xFFE7F0E9);
  static const border = Color(0xFFDCE5DE);
  static const ink = Color(0xFF151D19);
  static const inkVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const onForestMuted = Color(0xFF9DB9A9);
  static const blue = Color(0xFF2563EB);
  static const blueSoft = Color(0xFFE3EDFF);
  static const warnBg = Color(0xFFFFF6E0);
  static const warnBorder = Color(0xFFF3E1B0);
  static const warnInk = Color(0xFF8A5A00);
  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(_radius),
  border: Border.all(color: _Palette.border),
  boxShadow: const [
    BoxShadow(color: Color(0x0A143224), blurRadius: 16, offset: Offset(0, 4)),
  ],
);

/// One parcel, start to finish: what it is, where it goes, the proof the buyer
/// needs, and the scan that moves it to the next stage.
class DeliveryDetailScreen extends StatefulWidget {
  const DeliveryDetailScreen({super.key, required this.parcel});

  final RiderParcel parcel;

  @override
  State<DeliveryDetailScreen> createState() => _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends State<DeliveryDetailScreen> {
  late RiderParcel _parcel;

  // Inline proof of delivery: the rider fills this on the parcel page, not in a
  // dialog, so the photo and recipient stay visible while they work.
  final _recipient = TextEditingController();
  final _cash = TextEditingController();
  final _proofFormKey = GlobalKey();
  XFile? _photo;
  String? _photoError;
  bool _busy = false;
  bool _returning = false;

  /// SKU, dimensions and handling the pickup screen reads for this parcel.
  ParcelExtras? _extras;

  /// The real driving route to the seller, when it can be measured.
  RoutePath? _pickupRoute;

  @override
  void initState() {
    super.initState();
    _parcel = widget.parcel;

    if (_parcel.stage == RiderStage.readyForPickup) {
      _loadPickupExtras();
      _measurePickupRoute();
    }
  }

  /// Package detail for Phase 1. A failure simply hides the extra rows.
  Future<void> _loadPickupExtras() async {
    final extras = await DeliveryFlowStore.instance.extras(_parcel.tracking);
    if (!mounted || extras == null) return;
    setState(() => _extras = extras);
  }

  /// Distance and ETA to the seller, calculated from the rider's own position
  /// and the seller's real address. Nothing is shown when it cannot be done.
  Future<void> _measurePickupRoute() async {
    final destination = sellerDestination(_parcel);
    if (destination.trimmedAddress.isEmpty && !destination.hasCoordinates) {
      return;
    }

    try {
      final location = await RiderLocationService.instance.current();
      final from = location.point;
      if (from == null || !mounted) return;

      final to = await PlaceGeocoder.instance.resolve(destination);
      if (to == null || !mounted) return;

      final route = await RouteService.instance.drivingRoute(from: from, to: to);
      if (!mounted) return;
      setState(() => _pickupRoute = route);
    } catch (_) {
      // A route that cannot be measured hides the row.
    }
  }

  String? get _pickupDistanceLabel {
    final route = _pickupRoute;
    if (route == null) return null;

    final km = route.distanceMeters / 1000;
    final minutes = (route.durationSeconds / 60).ceil();
    return '${km.toStringAsFixed(1)} km · ~$minutes min';
  }

  @override
  void dispose() {
    _recipient.dispose();
    _cash.dispose();
    super.dispose();
  }

  bool get _needsProof =>
      riderScanTypeFor(_parcel) == 'delivered' &&
      _parcel.stage != RiderStage.deliveryFailed;

  String _money(double value) => '₱${value.toStringAsFixed(2)}';

  // ---------------------------------------------------------------------------
  // Logic & routing: unchanged from the original screen.
  // ---------------------------------------------------------------------------

  // ── Contact and navigation ────────────────────────────────────────────────
  Future<void> _callBuyer() async {
    final uri = Uri(scheme: 'tel', path: _parcel.contact);
    if (!await launchUrl(uri) && mounted) {
      _snack('Could not open the phone app.');
    }
  }

  /// Phase 1: the seller's own number, handed to the phone's dialer.
  Future<void> _callSeller() async {
    final opened = await PhoneLauncher.call(_parcel.contact);
    if (!opened && mounted) _snack('Could not open the phone app.');
  }

  /// Phase 1: the seller note, opened in the phone's message app.
  Future<void> _chatSeller() async {
    final message = sellerPickupMessage(
      trackingNumber: _parcel.tracking,
      riderName: RiderSession.instance.name,
    );

    final opened = await PhoneLauncher.message(
      rawNumber: _parcel.contact,
      message: message,
    );
    if (!opened && mounted) _showMessageFallback(message);
  }

  /// Shown when the phone has no message app, so the note is still usable.
  Future<void> _showMessageFallback(String text) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Message',
          style: TextStyle(
            color: _Palette.ink,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            text,
            style: const TextStyle(fontSize: 12.5, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(dialogContext);
              _snack('Message copied.');
            },
            child: const Text('Copy'),
          ),
        ],
      ),
    );
  }

  /// True when the seller number can be cleaned into something usable.
  bool get _sellerReachable => cleanPhoneNumber(_parcel.contact) != null;

  Future<void> _openMap() async {
    final query = Uri.encodeComponent(_parcel.address);
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      _snack('Could not open the map app.');
    }
  }

  /// Turn-by-turn directions to the side of the order the status points at:
  /// the seller before pickup, the buyer after it.
  Future<void> _navigate() async {
    final plan = getDestinationByStatus(_parcel);
    if (!plan.hasDestination) {
      _snack(plan.message);
      return;
    }

    final destination = plan.destination!;
    final point = await PlaceGeocoder.instance.resolve(destination);
    if (!mounted) return;

    final opened = await NavigationLauncher.startNavigation(
      destination,
      point: point,
    );
    if (!opened && mounted) {
      _snack('Could not open your maps app. Check that a maps app is installed.');
    }
  }

  void _openRoute() {
    final plan = getDestinationByStatus(_parcel);
    if (!plan.hasDestination) {
      _snack(plan.message);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RouteMapScreen(parcel: _parcel)),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Proof of delivery ─────────────────────────────────────────────────────
  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final captured = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (captured == null || !mounted) return;
      final bytes = await captured.length();
      if (!mounted) return;
      if (bytes > 5 * 1024 * 1024) {
        setState(() => _photoError = 'Photo must be 5 MB or smaller.');
        return;
      }
      setState(() {
        _photo = captured;
        _photoError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photoError = source == ImageSource.camera
            ? 'Could not open the camera. Check camera permission and retry.'
            : 'Could not open the gallery. Check photo permission and retry.';
      });
    }
  }

  /// Everything the proof needs is checked before the camera opens, so the
  /// rider is not left holding a scan they cannot submit.
  String? _proofProblem() {
    if (_recipient.text.trim().length < 2) {
      return 'Enter the recipient name in Proof of delivery.';
    }
    if (_photo == null) {
      return 'Take or choose a delivery photo in Proof of delivery.';
    }
    if (_parcel.cashToCollect != null) {
      final due = _parcel.cashToCollect!;
      final entered = double.tryParse(_cash.text.trim());
      if (entered == null || (entered - due).abs() >= 0.005) {
        return 'Enter exactly ${_money(due)} cash collected.';
      }
    }
    return null;
  }

  void _showProofProblem(String message) {
    _snack(message);
    final formContext = _proofFormKey.currentContext;
    if (formContext != null) {
      Scrollable.ensureVisible(
        formContext,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.1,
      );
    }
  }

  // ── Scanning ──────────────────────────────────────────────────────────────
  Future<void> _scan() async {
    final type = riderScanTypeFor(_parcel);
    if (type == null || _busy) return;

    if (type == 'delivered') {
      final problem = _proofProblem();
      if (problem != null) {
        _showProofProblem(problem);
        return;
      }
    }

    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => ParcelScannerScreen(
          expectedCode: _parcel.tracking,
          // The printed label can carry the waybill number while the parcel
          // row still holds the order number; both identify this parcel.
          expectedCodes: [_parcel.labelCode],
          actionLabel: riderScanLabelFor(type),
        ),
      ),
    );
    if (!mounted || scanned == null) return;

    final deliveredOnAttempt = getAttemptState(_parcel).nextNumber;

    setState(() => _busy = true);
    try {
      await RiderWorkStore.instance.completeScan(
        _parcel,
        type,
        recipientName: _recipient.text,
        photoPath: _photo?.path,
        cashCollected: _parcel.cashToCollect == null
            ? null
            : double.tryParse(_cash.text.trim()),
      );
      if (!mounted) return;

      setState(() {
        _photo = null;
        _recipient.clear();
        _cash.clear();
      });

      if (type == 'delivered') {
        await DeliveryAttemptStore.instance.recordDelivered(_parcel);
        if (!mounted) return;
        _snack(
          'Delivered on attempt $deliveredOnAttempt. The buyer, the seller and '
          'your Station Hub now show this parcel as delivered.',
        );
        Navigator.pop(context);
        return;
      }

      // Tell the seller their parcel was collected. This only writes their
      // notification; a failure here can never undo the scan above.
      if (type == 'pickup') {
        await RiderApi.instance.sellerPickupNotice(_parcel.tracking);
      }

      if (!mounted) return;
      final updated = RiderWorkStore.instance.find(_parcel.tracking);

      if (updated == null) {
        // The parcel is now at the hub (or with the next hub) and no longer
        // this rider's task, so there is nothing left on this page. Phase 3
        // only opens once the hub dispatches it to a rider.
        _snack(
          type == 'origin_arrival'
              ? 'Dropped at the hub. Awaiting hub dispatch — Phase 3 opens '
                    'when the hub sends it out for delivery.'
              : 'Scan saved. The parcel is no longer assigned to you.',
        );
        Navigator.pop(context);
        return;
      }

      setState(() => _parcel = updated);
      _snack('Scan saved. Seller and buyer tracking is updated.');
    } on RiderApiException catch (error) {
      if (mounted) _snack(error.message);
    } catch (_) {
      if (mounted) {
        _snack('Could not save the scan. Check your connection and retry.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pulls a fresh copy of this parcel from the rider's Station Hub.
  Future<void> _reloadParcel() async {
    await RiderWorkStore.instance.refreshParcels();
    final updated = RiderWorkStore.instance.find(_parcel.tracking);
    if (!mounted || updated == null) return;
    setState(() => _parcel = updated);
  }

  /// The same reload, reporting to the out-for-delivery screen when it fails
  /// or when the parcel is no longer this rider's task.
  Future<String?> _refreshOutForDelivery() async {
    await RiderWorkStore.instance.refreshParcels();
    if (!mounted) return null;

    final updated = RiderWorkStore.instance.find(_parcel.tracking);
    if (updated == null) {
      return RiderWorkStore.instance.error ??
          'This parcel is no longer assigned to you. It may have been handed '
              'over or returned to your Station Hub.';
    }

    setState(() => _parcel = updated);
    return null;
  }

  /// "Arrived at Buyer Location": opens Phase 4, where the cash, the photo and
  /// the signature are recorded in one request.
  ///
  /// The handover itself still completes through the existing delivered status
  /// and the same order history, notifications and COD ledger as before.
  Future<void> _arrivedAtBuyer() async {
    if (_busy) return;
    final parcel = _parcel;

    final completed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DeliveryHandoverScreen(
          parcel: parcel,
          onIssue: _startFailedAttempt,
          onReschedule: _reschedule,
          onCompleted: () {
            DeliveryAttemptStore.instance.recordDelivered(parcel);
          },
        ),
      ),
    );
    if (!mounted) return;

    if (completed == true) {
      _snack(
        'Delivered. The buyer, the seller and your Station Hub now show this '
        'parcel as delivered.',
      );
      Navigator.pop(context);
    }
  }

  Future<void> _reschedule() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_radius + 8),
        ),
        title: const Text(
          'Reschedule delivery?',
          style: TextStyle(
            color: _Palette.forestDeep,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: const Text(
          'This parcel will be booked for tomorrow\'s delivery run. The buyer '
          'and seller will be told the new date.',
          style: TextStyle(color: _Palette.inkVariant, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: _Palette.outline),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: _Palette.secondary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Reschedule'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await RiderWorkStore.instance.reschedule(_parcel);
      final updated = RiderWorkStore.instance.find(_parcel.tracking);
      if (!mounted) return;
      if (updated != null) setState(() => _parcel = updated);
      _snack('Delivery rescheduled for tomorrow.');
    } on RiderApiException catch (error) {
      if (mounted) _snack(error.message);
    } catch (_) {
      if (mounted) {
        _snack('Could not reschedule. Check your connection and retry.');
      }
    }
  }

  // ── Failed delivery attempts ──────────────────────────────────────────────

  /// Opens the checklist for the next failed attempt. The attempt number and
  /// the 3-attempt limit both come from [getAttemptState].
  Future<void> _startFailedAttempt() async {
    final attempt = getAttemptState(_parcel);
    final blocked = attempt.blockedMessage;
    if (blocked != null) {
      _snack(blocked);
      return;
    }

    final result = await showModalBottomSheet<AttemptSubmitResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FailedAttemptSheet(
        parcel: _parcel,
        attemptNumber: attempt.nextNumber,
        onSubmit: _submitFailedAttempt,
      ),
    );
    if (!mounted || result == null) return;

    final updated = RiderWorkStore.instance.find(_parcel.tracking);
    if (updated != null) setState(() => _parcel = updated);
    setState(() {});
    _snack(result.message);
  }

  /// Saves one failed attempt through the existing rider API, then books the
  /// next attempt for tomorrow. Nothing new is written to the backend.
  Future<AttemptSubmitResult> _submitFailedAttempt(
    FailedAttemptDraft draft,
  ) async {
    final before = getAttemptState(_parcel);
    if (before.locked) {
      throw RiderApiException(
        before.blockedMessage ?? 'This parcel cannot be attempted again.',
      );
    }
    if (!before.canAttemptNow) {
      throw RiderApiException(
        before.blockedMessage ?? 'You already used today\'s attempt.',
      );
    }

    // Existing endpoint: marks the delivery failed, opens a Station Hub
    // exception and notifies the buyer with the same bell the app already uses.
    await RiderApi.instance.reportFailure(_parcel.id, draft.reason);

    await DeliveryAttemptStore.instance.recordAttempt(
      _parcel,
      DeliveryAttemptRecord(
        number: draft.number,
        at: draft.at,
        reason: draft.reason,
        note: draft.note,
        photoPath: draft.photoPath,
        latitude: draft.latitude,
        longitude: draft.longitude,
        arrived: draft.arrived,
        called: draft.called,
        messaged: draft.messaged,
        waited: draft.waited,
        waitedSeconds: draft.waitedSeconds,
      ),
    );

    final after = getAttemptState(_parcel);

    // Attempts 1 and 2 go back into the queue for the next day. The 3rd failed
    // attempt (or a refusal) leaves the parcel locked for the seller instead.
    if (!after.locked) {
      try {
        await RiderApi.instance.rescheduleDelivery(_parcel.id);
      } catch (_) {
        // The attempt is already recorded; the Station Hub can reschedule it.
      }
    }

    await RiderWorkStore.instance.refresh();

    final next = after.nextAttemptDate;
    final message = after.locked
        ? (after.refused
              ? 'Refused by buyer - Return to Seller. The buyer and your Station '
                    'Hub have been notified.'
              : 'Failed after ${after.used} attempts - Return to Seller. The '
                    'buyer and your Station Hub have been notified.')
        : '${after.failedLabel}. The next attempt is '
              '${next == null ? 'tomorrow' : phDateLabel(next)}. The buyer has '
              'been notified.';

    return AttemptSubmitResult(
      attemptNumber: draft.number,
      message: message,
      locked: after.locked,
      returnedToSeller: after.returnedToSeller,
    );
  }

  /// The rider handed the locked parcel back for the seller.
  Future<void> _markReturnedToSeller() async {
    if (_returning) return;
    setState(() => _returning = true);

    try {
      await DeliveryAttemptStore.instance.markReturnedToSeller(_parcel);
      if (!mounted) return;
      setState(() {});
      _snack(
        'Marked as returned to seller. Hand the parcel to your Station Hub.',
      );
    } finally {
      if (mounted) setState(() => _returning = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Design
  // ---------------------------------------------------------------------------

  // ── Screen ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final stage = _parcel.stage;
    final scanType = riderScanTypeFor(_parcel);
    final failed = stage == RiderStage.deliveryFailed;
    final attempt = getAttemptState(_parcel);
    final tracksAttempts = _parcel.assignment == 'delivery';

    // Pickup from the seller has its own redesigned layout.
    if (stage == RiderStage.readyForPickup) {
      return _buildPickupScreen(scanType);
    }

    // Phase 2 — the parcel is with the rider and must be handed to the hub.
    // It reuses _scan, so the scanner and the drop-off scan are the existing
    // ones and no other stage is affected.
    if (stage == RiderStage.onTheWayToHub) {
      return HubDropoffScreen(
        parcel: _parcel,
        busy: _busy,
        onScan: _scan,
        onRefresh: _reloadParcel,
      );
    }

    // Phase 3 — the rider is on the way to the buyer. It reuses the existing
    // delivered and failed-attempt actions owned by this page, so no other
    // stage or endpoint changes.
    if (stage == RiderStage.onTheWayToBuyer) {
      return OutForDeliveryScreen(
        parcel: _parcel,
        busy: _busy,
        onArrived: _arrivedAtBuyer,
        onUnreachable: _startFailedAttempt,
        onRefresh: _refreshOutForDelivery,
        onOpenRoute: _openRoute,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(stage, attempt),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tracksAttempts) ...[
                      AttemptProgressCard(state: attempt),
                      const SizedBox(height: 16),
                    ],
                    if (_parcel.isCod) ...[
                      _buildCashCard(),
                      const SizedBox(height: 16),
                    ],
                    if (!failed) ...[
                      _buildDeliveryWindowCard(),
                      const SizedBox(height: 16),
                    ],
                    _buildRouteSection(),
                    const SizedBox(height: 22),
                    _buildStopSection(),
                    const SizedBox(height: 22),
                    _buildMapSection(),
                    const SizedBox(height: 22),
                    if (_needsProof) ...[
                      _buildProofSection(),
                      const SizedBox(height: 22),
                    ],
                    _buildStageSteps(stage),
                    if (tracksAttempts && attempt.locked) ...[
                      const SizedBox(height: 20),
                      AttemptResultCard(
                        state: attempt,
                        busy: _returning,
                        onMarkReturned: _markReturnedToSeller,
                      ),
                    ],
                    if (tracksAttempts && attempt.records.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      AttemptHistorySection(state: attempt),
                    ],
                    if (failed && !attempt.locked) ...[
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _reschedule,
                        style: FilledButton.styleFrom(
                          backgroundColor: _Palette.secondary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        icon: const Icon(Icons.event_repeat_rounded, size: 20),
                        label: const Text('Reschedule for tomorrow'),
                      ),
                    ],
                    // A failed delivery is reported against the delivery the
                    // Station Hub queued; pickups have no delivery row yet.
                    if (!failed && tracksAttempts && !attempt.locked) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _busy ? null : _startFailedAttempt,
                          style: TextButton.styleFrom(
                            foregroundColor: _Palette.error,
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          icon: const Icon(Icons.report_problem_outlined),
                          label: Text(
                            attempt.attemptedToday
                                ? 'Attempt logged today'
                                : 'Attempt failed',
                          ),
                        ),
                      ),
                      if (attempt.attemptedToday &&
                          attempt.blockedMessage != null)
                        Text(
                          attempt.blockedMessage!,
                          style: const TextStyle(
                            color: _Palette.outline,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: scanType == null || attempt.locked
            ? null
            : _buildBottomBar(scanType),
      ),
    );
  }

  // ── Deep forest header ────────────────────────────────────────────────────
  Widget _buildHeader(RiderStage stage, DeliveryAttemptState attempt) {
    final topInset = MediaQuery.of(context).padding.top;
    final style = _stageStyle(stage);

    const radius = BorderRadius.only(
      bottomLeft: Radius.circular(36),
      bottomRight: Radius.circular(36),
    );

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_Palette.forest, _Palette.forestEnd],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x2E001D10),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Concentric rings for optical depth.
          const Positioned(
            right: -64,
            top: -64,
            child: _Ring(size: 224, alpha: 13),
          ),
          const Positioned(
            right: -24,
            top: -24,
            child: _Ring(size: 144, alpha: 26),
          ),
          const Positioned(
            left: 90,
            bottom: -110,
            child: _Glow(size: 250, color: Color(0x146FFBBE)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, topInset + 10, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Back',
                      child: Tooltip(
                        message: 'Back',
                        child: Material(
                          color: Colors.white.withAlpha(26),
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.pop(context),
                            child: const SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: style.bg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        riderStageBadge(stage),
                        style: TextStyle(
                          color: style.fg,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _parcel.tracking,
                        style: const TextStyle(
                          color: _Palette.onForestMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        riderStageTitle(_parcel),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        riderStageSubtitle(_parcel),
                        style: const TextStyle(
                          color: Color(0xFFADCEBA),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _HeaderChip(
                            icon: Icons.schedule_rounded,
                            label: _parcel.etaLabel,
                          ),
                          _HeaderChip(
                            icon: Icons.inventory_2_outlined,
                            label: _parcel.items,
                          ),
                        ],
                      ),
                      if (_parcel.assignment == 'delivery') ...[
                        const SizedBox(height: 12),
                        AttemptProgress(state: attempt, onDark: true),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The scan action, docked at the bottom under the thumb.
  Widget _buildBottomBar(String scanType) {
    const radius = BorderRadius.all(Radius.circular(18));

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _Palette.surface)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F143224),
            blurRadius: 20,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Opacity(
            opacity: _busy ? 0.85 : 1,
            child: Container(
              height: 56,
              decoration: const BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [_Palette.secondary, _Palette.forest],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x40006C49),
                    blurRadius: 20,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _busy ? null : _scan,
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.qr_code_scanner_rounded,
                                color: _Palette.mint,
                                size: 24,
                              ),
                        const SizedBox(width: 10),
                        Text(
                          _busy ? 'Saving…' : riderScanLabelFor(scanType),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── COD cash the rider must collect at handover ───────────────────────────
  Widget _buildCashCard() {
    final amount = _money(_parcel.cashToCollect!);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _Palette.warnBg,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: _Palette.warnBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.payments_outlined, color: _Palette.warnInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Collect $amount cash',
                  style: const TextStyle(
                    color: _Palette.forestDeep,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Ask the buyer for the exact amount. You will enter it when you '
                  'submit the delivery proof.',
                  style: TextStyle(
                    color: Color(0xFF4B5A50),
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryWindowCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _Palette.surfaceLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _Palette.secondary.withAlpha(26)),
            ),
            child: const Icon(Icons.timer_outlined, color: _Palette.secondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Delivery window',
                  style: TextStyle(
                    color: _Palette.ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      color: _Palette.inkVariant,
                      fontSize: 12.5,
                    ),
                    children: [
                      const TextSpan(text: 'Deliver before '),
                      TextSpan(
                        text: _parcel.cutoffLabel,
                        style: const TextStyle(
                          color: _Palette.secondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const TextSpan(text: ' today'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Route: pickup point → drop-off ────────────────────────────────────────
  Widget _buildRouteSection() {
    // The status decides the destination; the rider never picks one.
    final plan = getDestinationByStatus(_parcel);
    final routeReady = plan.hasDestination;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Route'),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: _cardDecoration(),
          child: Column(
            children: [
              _RouteStop(
                icon: Icons.store_mall_directory_outlined,
                color: _Palette.secondary,
                label: 'Pickup',
                name: _parcel.seller,
                address: _parcel.sellerAddress,
                last: false,
              ),
              const SizedBox(height: 8),
              _RouteStop(
                icon: Icons.flag_outlined,
                color: _Palette.blue,
                label: 'Drop-off',
                name: _parcel.buyer,
                address: _parcel.address,
                last: true,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: routeReady ? _openRoute : null,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _Palette.ink,
                        backgroundColor: _Palette.surfaceLow,
                        side: const BorderSide(color: _Palette.border),
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(
                        Icons.map_outlined,
                        size: 18,
                        color: _Palette.secondary,
                      ),
                      label: const Text('View route'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: routeReady ? _navigate : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: _Palette.secondary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(Icons.navigation_outlined, size: 18),
                      label: const Text('Navigate'),
                    ),
                  ),
                ],
              ),
              if (!routeReady) ...[
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: _Palette.outline,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        plan.message,
                        style: const TextStyle(
                          color: _Palette.inkVariant,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStopSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Recipient'),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          decoration: _cardDecoration(),
          child: Column(
            children: [
              _DetailRow(
                icon: Icons.person_outline_rounded,
                label: 'Name',
                value: _parcel.buyer,
              ),
              const Divider(height: 1, color: _Palette.surface),
              _DetailRow(
                icon: Icons.call_outlined,
                label: 'Contact',
                value: _parcel.contact,
                actionLabel: 'Call',
                onAction: _callBuyer,
              ),
              const Divider(height: 1, color: _Palette.surface),
              _DetailRow(
                icon: Icons.location_on_outlined,
                label: 'Address',
                value: _parcel.address,
                actionLabel: 'Map',
                onAction: _openMap,
              ),
              if (_parcel.notes.isNotEmpty) ...[
                const Divider(height: 1, color: _Palette.surface),
                _DetailRow(
                  icon: Icons.sticky_note_2_outlined,
                  label: 'Note',
                  value: _parcel.notes,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMapSection() {
    return GestureDetector(
      onTap: _openRoute,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_Palette.forestDeep, _Palette.forest],
          ),
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26001D10),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.route_outlined, color: _Palette.mint),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Open the route',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Stops, distance and estimated time',
                    style: TextStyle(
                      color: _Palette.onForestMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withAlpha(26),
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: _Palette.outline, fontSize: 14),
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
      floatingLabelStyle: const TextStyle(
        color: _Palette.secondary,
        fontWeight: FontWeight.w700,
      ),
      prefixIcon: Icon(icon, size: 20, color: _Palette.outline),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(_Palette.border),
      enabledBorder: border(_Palette.border),
      focusedBorder: border(_Palette.secondary, 1.5),
    );
  }

  Widget _buildProofSection() {
    return Container(
      key: _proofFormKey,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('Proof of delivery'),
          const SizedBox(height: 6),
          const Text(
            'Fill this in before scanning the parcel at the buyer\'s door.',
            style: TextStyle(
              color: _Palette.outline,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _recipient,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(
              color: _Palette.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            decoration: _fieldDecoration(
              label: 'Received by',
              hint: 'Name of the person who took the parcel',
              icon: Icons.person_outline_rounded,
            ),
          ),
          if (_parcel.cashToCollect != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _cash,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(
                color: _Palette.ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: _fieldDecoration(
                label: 'Cash collected',
                hint: _money(_parcel.cashToCollect!),
                icon: Icons.payments_outlined,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _PhotoButton(
                  icon: Icons.photo_camera_outlined,
                  label: 'Take photo',
                  onTap: () => _pickPhoto(ImageSource.camera),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PhotoButton(
                  icon: Icons.photo_library_outlined,
                  label: 'Choose photo',
                  onTap: () => _pickPhoto(ImageSource.gallery),
                ),
              ),
            ],
          ),
          if (_photoError != null) ...[
            const SizedBox(height: 10),
            Text(
              _photoError!,
              style: const TextStyle(color: _Palette.error, fontSize: 12.5),
            ),
          ],
          if (_photo != null) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  Image.file(
                    File(_photo!.path),
                    width: double.infinity,
                    height: 168,
                    fit: BoxFit.cover,
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        tooltip: 'Remove photo',
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        onPressed: () => setState(() => _photo = null),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Stage steps: where the parcel is in the run ───────────────────────────
  Widget _buildStageSteps(RiderStage stage) {
    final steps = <String>[
      'Pick up from the seller',
      'Drop at the station hub',
      'Out for delivery',
      'Delivered to the buyer',
    ];
    final current = switch (stage) {
      RiderStage.readyForPickup => 0,
      RiderStage.onTheWayToHub => 1,
      RiderStage.forDelivery => 2,
      RiderStage.onTheWayToBuyer => 3,
      _ => 0,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Progress'),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: _cardDecoration(),
          child: Column(
            children: [
              for (var index = 0; index < steps.length; index++)
                _StepRow(
                  label: steps[index],
                  done: index < current,
                  active: index == current,
                  last: index == steps.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // Pickup from seller: redesigned layout (stitch "Pickup from Seller").
  // Uses the same handlers as before (_scan, _openRoute, Navigator.pop).
  // ===========================================================================

  Widget _buildPickupScreen(String? scanType) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPickupHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildWaybillCard(),
                    const SizedBox(height: 16),
                    _buildPickupAddressCard(),
                    const SizedBox(height: 16),
                    _buildPickupParcelCard(),
                    const SizedBox(height: 16),
                    _buildPickupProgress(),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: scanType == null
            ? null
            : _buildPickupDock(scanType),
      ),
    );
  }

  BoxDecoration _pickupCardDecoration() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _Palette.border),
    boxShadow: const [
      BoxShadow(color: Color(0x0D143224), blurRadius: 16, offset: Offset(0, 4)),
    ],
  );

  Widget _pickupCircleButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.white.withAlpha(26),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPickupHeader() {
    final topInset = MediaQuery.of(context).padding.top;

    const radius = BorderRadius.only(
      bottomLeft: Radius.circular(32),
      bottomRight: Radius.circular(32),
    );

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: radius,
        color: _Palette.forest,
        boxShadow: [
          BoxShadow(
            color: Color(0x2E143224),
            blurRadius: 30,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          const Positioned(
            right: -48,
            top: -48,
            child: _Ring(size: 192, alpha: 13),
          ),
          const Positioned(
            right: -16,
            top: -16,
            child: _Ring(size: 128, alpha: 26),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _pickupCircleButton(
                      icon: Icons.arrow_back_rounded,
                      label: 'Back',
                      onTap: () => Navigator.pop(context),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(26),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withAlpha(38)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF2ECC71),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Awaiting Pickup',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Keeps the pill centred, like the redesign's three-slot row.
                    const SizedBox(width: 40, height: 40),
                  ],
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Phase 1: Merchant Handover',
                        style: TextStyle(
                          color: Color(0xFF7B9B88),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Pickup from Seller',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Waybill + merchant identity ───────────────────────────────────────────
  Widget _buildWaybillCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _pickupCardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'WAYBILL REFERENCE',
                      style: TextStyle(
                        color: _Palette.outline,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _parcel.tracking,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _Palette.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: _Palette.surface,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _parcel.tracking));
                    _snack('Waybill copied.');
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          size: 16,
                          color: _Palette.secondary,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Copy',
                          style: TextStyle(
                            color: _Palette.secondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _Palette.border),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _Palette.surfaceLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _Palette.border),
                ),
                child: const Icon(
                  Icons.storefront_outlined,
                  color: _Palette.secondary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _parcel.seller,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _Palette.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Seller (Merchant)',
                      style: TextStyle(color: _Palette.outline, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _PickupContactButton(
                icon: Icons.call_outlined,
                label: 'Call seller',
                enabled: _sellerReachable,
                onTap: _callSeller,
              ),
              const SizedBox(width: 6),
              _PickupContactButton(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Chat seller',
                enabled: _sellerReachable && _parcel.tracking.trim().isNotEmpty,
                onTap: _chatSeller,
              ),
            ],
          ),
          if (!_sellerReachable) ...[
            const SizedBox(height: 8),
            const Text(
              'No usable seller number is saved, so Call and Chat are off.',
              style: TextStyle(color: _Palette.outline, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  // ── Pickup address + navigate button ──────────────────────────────────────
  Widget _buildPickupAddressCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _pickupCardDecoration(),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: _Palette.surface,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.pin_drop_outlined,
                  size: 20,
                  color: _Palette.secondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PICKUP ADDRESS',
                      style: TextStyle(
                        color: _Palette.secondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _parcel.sellerAddress,
                      style: const TextStyle(
                        color: _Palette.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    if (_pickupDistanceLabel != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.near_me_outlined,
                            size: 14,
                            color: _Palette.secondary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _pickupDistanceLabel!,
                              style: const TextStyle(
                                color: _Palette.secondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_parcel.notes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _Palette.surfaceLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _Palette.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: _Palette.outline,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: const TextStyle(
                                    color: _Palette.inkVariant,
                                    fontSize: 12,
                                    height: 1.35,
                                  ),
                                  children: [
                                    const TextSpan(
                                      text: 'Note: ',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    TextSpan(text: _parcel.notes),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: _Palette.surface,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _openRoute,
              child: const SizedBox(
                width: double.infinity,
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.near_me_outlined,
                      size: 18,
                      color: _Palette.secondary,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Navigate to Seller',
                      style: TextStyle(
                        color: _Palette.secondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Parcel details + COD ──────────────────────────────────────────────────
  Widget _buildPickupParcelCard() {
    final cash = _parcel.cashToCollect;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _pickupCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                color: _Palette.secondary,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Parcel & Package Details',
                  style: TextStyle(
                    color: _Palette.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: _Palette.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _parcel.isCod ? 'Cash on Delivery' : 'Prepaid',
                  style: const TextStyle(
                    color: _Palette.inkVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _Palette.surfaceLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _Palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPickupItemsBlock(),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: _Palette.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _PickupInfoChip(
                          label: 'Pickup window',
                          value: _parcel.etaLabel,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _PickupInfoChip(
                          label: 'Payment',
                          value: _parcel.isCod ? 'COD' : 'Prepaid',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _PickupInfoChip(
                          label: 'Cut-off',
                          value: _parcel.cutoffLabel,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_parcel.isCod && cash != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _Palette.surface.withAlpha(150),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _Palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.payments_outlined,
                        size: 18,
                        color: _Palette.secondary,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Cash on Delivery (COD)',
                        style: TextStyle(
                          color: _Palette.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _Palette.border),
                    ),
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          color: _Palette.inkVariant,
                          fontSize: 12,
                        ),
                        children: [
                          const TextSpan(
                            text: 'Amount to collect from buyer later: ',
                          ),
                          TextSpan(
                            text: _money(cash),
                            style: const TextStyle(
                              color: _Palette.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The product the seller assigned, its SKU, quantity, weight, dimensions
  /// and handling. A row with no value is left out entirely.
  Widget _buildPickupItemsBlock() {
    final product = _parcel.product;
    final lines = _extras?.lines ?? const <ParcelExtraLine>[];
    final first = lines.isNotEmpty ? lines.first : null;

    final name = product != null && product.hasName
        ? product.name
        : (first?.name ?? '');
    final more = product?.moreLabel;
    final weight = product?.weightKg ?? first?.weightKg;
    final qty = lines.isEmpty
        ? null
        : lines.fold<int>(0, (total, line) => total + line.qty);
    final sku = first?.sku.trim() ?? '';
    final dimensions = first?.dimensions;
    final handling = first?.handling;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ITEMS',
          style: TextStyle(
            color: _Palette.outline,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          name.isNotEmpty ? name : _parcel.items,
          style: const TextStyle(
            color: _Palette.ink,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        if (more != null) ...[
          const SizedBox(height: 4),
          Text(
            more,
            style: const TextStyle(
              color: _Palette.secondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        if (sku.isNotEmpty || qty != null) ...[
          const SizedBox(height: 4),
          Text(
            [
              if (sku.isNotEmpty) 'SKU: $sku',
              if (qty != null) 'Qty: $qty',
            ].join(' · '),
            style: const TextStyle(
              color: _Palette.inkVariant,
              fontSize: 12,
            ),
          ),
        ],
        if (weight != null || dimensions != null || handling != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PickupInfoChip(
                  label: 'Weight',
                  value: weight == null
                      ? '—'
                      : '${weight.toStringAsFixed(2)} kg',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PickupInfoChip(
                  label: 'Dimensions',
                  value: dimensions ?? '—',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PickupInfoChip(
                  label: 'Handling',
                  value: handling ?? '—',
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'Label: ${_parcel.labelCode}',
          style: const TextStyle(
            color: _Palette.inkVariant,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  // ── Progress timeline ─────────────────────────────────────────────────────
  Widget _buildPickupProgress() {
    const steps = [
      ('Pick up from the seller', 'Awaiting pickup'),
      ('Drop at the station hub', 'Pending pickup completion'),
      ('Out for delivery', 'Pending hub dispatch'),
      ('Delivered to the buyer', 'Pending arrival & payment collection'),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _pickupCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 16,
                decoration: BoxDecoration(
                  color: _Palette.forestDeep,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Progress',
                style: TextStyle(
                  color: _Palette.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < steps.length; i++)
            _PickupStep(
              title: steps[i].$1,
              subtitle: steps[i].$2,
              active: i == 0,
              last: i == steps.length - 1,
            ),
        ],
      ),
    );
  }

  // ── Bottom dock: scan & confirm pickup ────────────────────────────────────
  Widget _buildPickupDock(String scanType) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _Palette.border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14143224),
            blurRadius: 24,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Opacity(
            opacity: _busy ? 0.85 : 1,
            child: Material(
              color: _Palette.secondary,
              borderRadius: BorderRadius.circular(30),
              clipBehavior: Clip.antiAlias,
              elevation: 6,
              shadowColor: const Color(0x4D006C49),
              child: InkWell(
                onTap: _busy ? null : _scan,
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.qr_code_scanner_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _busy ? 'Saving…' : riderScanLabelFor(scanType),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  _StageStyle _stageStyle(RiderStage stage) => switch (stage) {
    RiderStage.readyForPickup => const _StageStyle(
      _Palette.warnInk,
      _Palette.warnBg,
    ),
    RiderStage.forDelivery => const _StageStyle(
      _Palette.blue,
      _Palette.blueSoft,
    ),
    RiderStage.deliveryFailed => const _StageStyle(
      _Palette.error,
      _Palette.errorContainer,
    ),
    _ => const _StageStyle(_Palette.mintInk, _Palette.mint),
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// Small widgets
// ─────────────────────────────────────────────────────────────────────────────

class _StageStyle {
  const _StageStyle(this.fg, this.bg);

  final Color fg, bg;
}

/// Compact labelled icon button used for the seller's Call and Chat actions.
class _PickupContactButton extends StatelessWidget {
  const _PickupContactButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: enabled ? _Palette.surfaceLow : _Palette.surface,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                icon,
                size: 19,
                color: enabled ? _Palette.secondary : _Palette.outline,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small label/value tile inside the pickup parcel card.
class _PickupInfoChip extends StatelessWidget {
  const _PickupInfoChip({required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _Palette.ink,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of the pickup progress timeline (title + subtitle).
class _PickupStep extends StatelessWidget {
  const _PickupStep({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.last,
  });

  final String title, subtitle;
  final bool active, last;

  @override
  Widget build(BuildContext context) {
    const outlineVariant = Color(0xFFC2C8C2);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: active ? _Palette.secondary : outlineVariant,
                      width: 2,
                    ),
                    boxShadow: active
                        ? const [
                            BoxShadow(
                              color: Color(0x33006C49),
                              spreadRadius: 4,
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Container(
                      width: active ? 10 : 6,
                      height: active ? 10 : 6,
                      decoration: BoxDecoration(
                        color: active ? _Palette.secondary : outlineVariant,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, color: _Palette.border),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 2, bottom: last ? 0 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: active
                                ? _Palette.secondary
                                : _Palette.inkVariant,
                            fontSize: 14,
                            fontWeight: active
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (active)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6CF8BB),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'In Progress',
                            style: TextStyle(
                              color: Color(0xFF00714D),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: active ? _Palette.secondary : _Palette.outline,
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.alpha});

  final double size;
  final int alpha;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withAlpha(alpha)),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withAlpha(0)]),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 16,
          decoration: BoxDecoration(
            color: _Palette.secondary,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: const TextStyle(
            color: _Palette.forestDeep,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(26),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withAlpha(38)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _Palette.mint),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteStop extends StatelessWidget {
  const _RouteStop({
    required this.icon,
    required this.color,
    required this.label,
    required this.name,
    required this.address,
    required this.last,
  });

  final IconData icon;
  final Color color;
  final String label, name, address;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withAlpha(26),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            if (!last)
              Container(
                width: 2,
                height: 30,
                decoration: BoxDecoration(
                  color: _Palette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: last ? 0 : 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    color: _Palette.outline,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _Palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  address,
                  style: const TextStyle(
                    fontSize: 12,
                    color: _Palette.inkVariant,
                    height: 1.35,
                  ),
                ),
                if (!last) const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String label, value;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: _Palette.surfaceLow,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: _Palette.secondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: _Palette.outline,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            Material(
              color: _Palette.surface,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    actionLabel!,
                    style: const TextStyle(
                      color: _Palette.secondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: _Palette.ink,
        side: const BorderSide(color: _Palette.border),
        backgroundColor: _Palette.surfaceLow,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      icon: Icon(icon, size: 18, color: _Palette.secondary),
      label: Text(label),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.label,
    required this.done,
    required this.active,
    required this.last,
  });

  final String label;
  final bool done, active, last;

  @override
  Widget build(BuildContext context) {
    final color = done || active ? _Palette.secondary : _Palette.border;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: done ? _Palette.secondary : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2),
              ),
              child: done
                  ? const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: Colors.white,
                    )
                  : active
                  ? Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: _Palette.secondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            if (!last)
              Container(
                width: 2,
                height: 26,
                color: done ? _Palette.secondary : _Palette.border,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: active || done ? FontWeight.w700 : FontWeight.w500,
                color: active || done ? _Palette.ink : _Palette.outline,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
