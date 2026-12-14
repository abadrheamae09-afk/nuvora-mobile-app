import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import '../../core/data/buyer_contact.dart';
import '../../core/data/delivery_time.dart';
import '../../core/data/phone_launcher.dart';
import '../../core/data/rider_session.dart';
import '../../core/data/rider_work.dart';
import '../../core/maps/live_location.dart';
import '../../core/maps/navigation_launcher.dart';
import '../../core/maps/place_geocoder.dart';
import '../../core/maps/route_plan.dart';
import '../../core/maps/route_service.dart';

/// Colours taken from the rider app's redesign, kept in step with the parcel
/// page and the hub drop-off screen.
class _Palette {
  static const forest = Color(0xFF143224);
  static const forestEnd = Color(0xFF0B2619);
  static const forestDeep = Color(0xFF001D10);
  static const secondary = Color(0xFF006C49);
  static const mint = Color(0xFF6FFBBE);
  static const mintInk = Color(0xFF005236);
  static const mintSoft = Color(0xFFDDF4E6);
  static const background = Color(0xFFF3FCF5);
  static const surfaceLow = Color(0xFFEDF6EF);
  static const surface = Color(0xFFE7F0E9);
  static const border = Color(0xFFDCE5DE);
  static const ink = Color(0xFF151D19);
  static const inkVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const onForestMuted = Color(0xFF9DB9A9);
  static const warnBg = Color(0xFFFFF6E0);
  static const warnBorder = Color(0xFFF3E1B0);
  static const warnInk = Color(0xFF8A5A00);
  static const error = Color(0xFFBA1A1A);
}

const double _radius = 18;

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(_radius),
  border: Border.all(color: _Palette.border),
  boxShadow: const [
    BoxShadow(color: Color(0x0A143224), blurRadius: 16, offset: Offset(0, 4)),
  ],
);

/// Phase 3 of 4: the rider has the parcel and is on the way to the buyer.
///
/// Every value here comes from the parcel payload the Station Hub already
/// sends. Actions are handed back to the parcel page, which owns the existing
/// delivered and failed-attempt flows, so this screen cannot move a parcel's
/// status in any new way.
class OutForDeliveryScreen extends StatefulWidget {
  const OutForDeliveryScreen({
    super.key,
    required this.parcel,
    required this.onArrived,
    required this.onUnreachable,
    required this.onRefresh,
    required this.onOpenRoute,
    this.busy = false,
  });

  final RiderParcel parcel;

  /// The existing proof-of-delivery action, owned by the parcel page.
  final Future<void> Function() onArrived;

  /// The existing buyer-unreachable / reschedule-attempt flow.
  final Future<void> Function() onUnreachable;

  /// Pulls a fresh copy of this parcel. Returns a message when it failed.
  final Future<String?> Function() onRefresh;

  /// Opens the existing in-app route map.
  final VoidCallback onOpenRoute;

  final bool busy;

  @override
  State<OutForDeliveryScreen> createState() => _OutForDeliveryScreenState();
}

class _OutForDeliveryScreenState extends State<OutForDeliveryScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  );

  bool _motionResolved = false;
  bool _loading = true;
  String? _error;

  bool _acting = false;
  bool _confirming = false;
  bool _measuring = true;
  RoutePath? _route;

  /// When the rider is expected at the buyer's door, from the real driving
  /// route. Null until (or unless) it can be calculated.
  DateTime? _etaAt;

  RiderParcel get _parcel => widget.parcel;

  /// The buyer's number and address are only shown while the delivery is
  /// active. A delivered, failed or returned parcel shows neither.
  bool get _deliveryActive => _parcel.stage == RiderStage.onTheWayToBuyer;

  /// Real phone details only while this delivery is live.
  String get _contactNumber => _deliveryActive ? _parcel.contact : '';

  @override
  void initState() {
    super.initState();
    _load();
    _measureRoute();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_motionResolved) return;
    _motionResolved = true;

    if (_reduceMotion(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  static bool _reduceMotion(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (media == null) return false;
    return media.disableAnimations || media.accessibleNavigation;
  }

  // ── Loading and ETA ───────────────────────────────────────────────────────

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);

    final error = await widget.onRefresh();
    if (!mounted) return;

    setState(() {
      _loading = false;
      _error = error;
    });
  }

  /// The distance and the ETA come from the rider's own position and the
  /// buyer's real address. When either cannot be resolved nothing is shown.
  Future<void> _measureRoute() async {
    final destination = buyerDestination(_parcel);
    if (destination.trimmedAddress.isEmpty && !destination.hasCoordinates) {
      if (mounted) setState(() => _measuring = false);
      return;
    }

    try {
      final location = await RiderLocationService.instance.current();
      final from = location.point;
      if (from == null || !mounted) {
        if (mounted) setState(() => _measuring = false);
        return;
      }

      final LatLng? to = await PlaceGeocoder.instance.resolve(destination);
      if (to == null || !mounted) {
        if (mounted) setState(() => _measuring = false);
        return;
      }

      final route = await RouteService.instance.drivingRoute(from: from, to: to);
      if (!mounted) return;

      setState(() {
        _route = route;
        _etaAt = DateTime.now().toUtc().add(
          Duration(seconds: route.durationSeconds.round()),
        );
        _measuring = false;
      });
    } catch (_) {
      // A route that cannot be measured simply hides the ETA and distance.
      if (mounted) setState(() => _measuring = false);
    }
  }

  // ── Contact ───────────────────────────────────────────────────────────────

  Future<void> _callBuyer() async {
    if (cleanPhoneNumber(_contactNumber) == null) {
      _snack('No buyer number available');
      return;
    }

    try {
      // The phone's own default dialer, never an app chooser.
      final opened = await PhoneLauncher.call(_contactNumber);
      if (!opened && mounted) _showNumberFallback('Could not open the phone app.');
    } catch (_) {
      if (mounted) _showNumberFallback('Could not open the phone app.');
    }
  }

  /// The exact message, or null when a value it needs is missing.
  String? _message() {
    final tracking = _parcel.tracking.trim();
    final rider = RiderSession.instance.name.trim();
    final riderReady = rider.isNotEmpty && rider != 'Nuvora Rider';

    if (tracking.isEmpty || !riderReady) return null;

    return outForDeliveryMessage(
      trackingNumber: tracking,
      riderName: rider,
      isCod: _parcel.isCod,
      codAmount: _parcel.cashToCollect,
    );
  }

  String? get _chatProblem {
    if (!_deliveryActive) return 'This delivery is closed.';
    if (cleanPhoneNumber(_contactNumber) == null) {
      return 'No buyer number available';
    }
    if (_parcel.tracking.trim().isEmpty) return 'No tracking number available';
    if (_message() == null) return 'Your rider name is not loaded yet';
    return null;
  }

  Future<void> _chatBuyer() async {
    final problem = _chatProblem;
    final text = _message();
    if (problem != null || text == null) {
      _snack(problem ?? 'Chat is not available right now.');
      return;
    }

    try {
      // The phone's own default message app, with the buyer and the exact
      // NUVORA message already in it.
      final opened = await PhoneLauncher.message(
        rawNumber: _contactNumber,
        message: text,
      );
      if (!opened && mounted) {
        await _showMessageFallback(text);
      }
    } catch (_) {
      if (mounted) await _showMessageFallback(text);
    }
  }

  Future<void> _showNumberFallback(String reason) async {
    final number = cleanPhoneNumber(_contactNumber);
    if (number == null) {
      _snack('No buyer number available');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Call the buyer',
          style: TextStyle(
            color: _Palette.forestDeep,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reason,
              style: const TextStyle(color: _Palette.inkVariant, fontSize: 13),
            ),
            const SizedBox(height: 10),
            SelectableText(
              number,
              style: const TextStyle(
                color: _Palette.ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: number));
              Navigator.pop(dialogContext);
              _snack('Number copied.');
            },
            child: const Text('Copy number'),
          ),
        ],
      ),
    );
  }

  Future<void> _showMessageFallback(String text) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'No message app available',
          style: TextStyle(
            color: _Palette.forestDeep,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            text,
            style: const TextStyle(
              color: _Palette.inkVariant,
              fontSize: 13,
              height: 1.45,
            ),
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
            child: const Text('Copy message'),
          ),
        ],
      ),
    );
  }

  // ── Existing actions ──────────────────────────────────────────────────────

  bool get _blocked => _acting || _confirming || widget.busy || _loading;

  Future<void> _confirmArrived() async {
    if (_blocked) return;
    setState(() => _confirming = true);

    final confirmed = await _confirm(
      title: "Arrived at the buyer's location?",
      message:
          'Collect the payment first, then take the proof of delivery. The '
          'buyer, the seller and your Station Hub are told once it is saved.',
      action: 'Continue',
    );
    if (!mounted) return;

    if (!confirmed) {
      setState(() => _confirming = false);
      return;
    }

    setState(() {
      _confirming = false;
      _acting = true;
    });
    try {
      await widget.onArrived();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _confirmUnreachable() async {
    if (_blocked) return;
    setState(() => _confirming = true);

    final confirmed = await _confirm(
      title: 'Buyer unreachable?',
      message:
          'The failed attempt is recorded and the buyer is told. Nothing is '
          'returned to the seller until the attempt limit is reached.',
      action: 'Continue',
    );
    if (!mounted) return;

    if (!confirmed) {
      setState(() => _confirming = false);
      return;
    }

    setState(() {
      _confirming = false;
      _acting = true;
    });
    try {
      await widget.onUnreachable();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: const TextStyle(
            color: _Palette.forestDeep,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(color: _Palette.inkVariant, fontSize: 14),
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
            child: Text(action),
          ),
        ],
      ),
    );

    return result == true;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _navigate() async {
    final destination = buyerDestination(_parcel);
    if (destination.trimmedAddress.isEmpty && !destination.hasCoordinates) {
      _snack('This parcel has no delivery address to navigate to.');
      return;
    }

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

  Future<void> _moreOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: _Palette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                minTileHeight: 52,
                leading: const Icon(
                  Icons.route_outlined,
                  color: _Palette.secondary,
                ),
                title: const Text(
                  'Open route map',
                  style: TextStyle(
                    color: _Palette.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  widget.onOpenRoute();
                },
              ),
              ListTile(
                minTileHeight: 52,
                leading: const Icon(Icons.refresh_rounded, color: _Palette.outline),
                title: const Text(
                  'Refresh parcel details',
                  style: TextStyle(
                    color: _Palette.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _load();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ── Screen ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: SingleChildScrollView(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                child: Column(
                  children: [
                    if (_loading) ...[
                      const _SkeletonCard(),
                      const SizedBox(height: 16),
                      const _SkeletonCard(tall: true),
                      const SizedBox(height: 16),
                      const _SkeletonCard(tall: true),
                    ] else if (_error != null)
                      _buildErrorCard(_error!)
                    else ...[
                      if (_parcel.outForDeliveryAt != null) ...[
                        _Reveal(
                          animation: _intro,
                          begin: 0.05,
                          child: _buildNoticeCard(_parcel.outForDeliveryAt!),
                        ),
                        const SizedBox(height: 16),
                      ],
                      _Reveal(
                        animation: _intro,
                        begin: 0.12,
                        child: _buildEtaCard(),
                      ),
                      const SizedBox(height: 16),
                      _Reveal(
                        animation: _intro,
                        begin: 0.2,
                        child: _buildBuyerCard(),
                      ),
                      const SizedBox(height: 16),
                      _Reveal(
                        animation: _intro,
                        begin: 0.28,
                        child: _buildPaymentCard(),
                      ),
                      const SizedBox(height: 16),
                      _Reveal(
                        animation: _intro,
                        begin: 0.36,
                        child: _buildProgressCard(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _error != null ? null : _buildBottomBar(),
      ),
    );
  }

  // ── Deep green curved header ──────────────────────────────────────────────
  Widget _buildHeader() {
    final topInset = MediaQuery.of(context).padding.top;
    final step = _phaseOf(_parcel.stage);
    final total = 4;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(32),
          bottomRight: Radius.circular(32),
        ),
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
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  children: [
                    _HeaderCircleButton(
                      icon: Icons.arrow_back_rounded,
                      label: 'Back',
                      onTap: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    _HeaderCircleButton(
                      icon: Icons.more_vert_rounded,
                      label: 'More options',
                      onTap: _moreOptions,
                    ),
                  ],
                ),
                _statusPill(),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _parcel.tracking.trim().isEmpty
                        ? 'WAYBILL PENDING'
                        : 'WAYBILL #${_parcel.tracking.trim()}',
                    style: const TextStyle(
                      color: _Palette.onForestMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(24),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Step ${step.clamp(1, total)} of $total',
                    style: const TextStyle(
                      color: _Palette.mint,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Out for Delivery',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _headerSubtitle(),
              style: const TextStyle(
                color: Color(0xFFADCEBA),
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var index = 0; index < total; index++) ...[
                  Expanded(
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        color: index < step
                            ? _Palette.mint
                            : Colors.white.withAlpha(30),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  if (index != total - 1) const SizedBox(width: 6),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusPill() {
    return Semantics(
      label: 'Status: En Route to Buyer',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF1D3B2B),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF2E5340)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: _Palette.mint,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            const Flexible(
              child: Text(
                'En Route to Buyer',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The real phase of the parcel in the four-step run.
  static int _phaseOf(RiderStage stage) => switch (stage) {
    RiderStage.readyForPickup => 1,
    RiderStage.onTheWayToHub => 2,
    RiderStage.forDelivery => 3,
    RiderStage.onTheWayToBuyer => 3,
    RiderStage.deliveryFailed => 3,
    RiderStage.linehaul => 2,
    RiderStage.delivered => 4,
  };

  String _headerSubtitle() {
    final phase = _phaseOf(_parcel.stage);
    final notified = _parcel.outForDeliveryAt != null
        ? 'Buyer notified ${phTimeLabel(_parcel.outForDeliveryAt!)}'
        : 'On the way to the buyer';

    return 'Phase $phase of 4: In transit • $notified';
  }

  // ── Automated notice the system really sent ───────────────────────────────
  Widget _buildNoticeCard(DateTime sentAt) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _Palette.mintSoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.mark_email_read_outlined,
              color: _Palette.mintInk,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: Text(
                        'AUTOMATED NOTICE SENT',
                        style: TextStyle(
                          color: _Palette.mintInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      phTimeLabel(sentAt),
                      style: const TextStyle(
                        color: _Palette.outline,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                const Text(
                  'Customer notified in the app: Out for delivery today',
                  style: TextStyle(
                    color: _Palette.inkVariant,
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

  // ── ETA and turn-by-turn navigation ───────────────────────────────────────
  Widget _buildEtaCard() {
    final minutes = _minutesAway;
    final km = _route == null ? null : _route!.distanceMeters / 1000;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _Palette.surfaceLow,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.schedule_rounded,
                  color: _Palette.secondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ESTIMATED ARRIVAL',
                      style: TextStyle(
                        color: _Palette.outline,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (_etaAt != null)
                      Text(
                        'ETA: ${phTimeLabel(_etaAt!)}',
                        style: const TextStyle(
                          color: _Palette.ink,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      )
                    else if (_measuring)
                      const Text(
                        'Calculating…',
                        style: TextStyle(
                          color: _Palette.outline,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              if (minutes != null)
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _Palette.mintSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          minutes == 1 ? '1 min away' : '$minutes mins away',
                          style: const TextStyle(
                            color: _Palette.mintInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (km != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${km.toStringAsFixed(1)} km remaining',
                          style: const TextStyle(
                            color: _Palette.outline,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _PrimaryAction(
            icon: Icons.navigation_rounded,
            label: 'Start Turn-by-Turn Navigation',
            trailing: Icons.arrow_forward_rounded,
            onTap: _navigate,
          ),
        ],
      ),
    );
  }

  int? get _minutesAway {
    final route = _route;
    if (route == null || route.durationSeconds <= 0) return null;
    return (route.durationSeconds / 60).ceil();
  }

  // ── Buyer card ────────────────────────────────────────────────────────────
  Widget _buildBuyerCard() {
    final name = _parcel.buyer.trim().isEmpty ? 'Buyer' : _parcel.buyer.trim();
    final number = cleanPhoneNumber(_contactNumber);
    final chatProblem = _chatProblem;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: _Palette.mintSoft,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _initials(name),
                  style: const TextStyle(
                    color: _Palette.mintInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _Palette.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    if (number != null) ...[
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            Icons.phone_outlined,
                            size: 14,
                            color: _Palette.outline,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              number,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _Palette.inkVariant,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else if (_deliveryActive) ...[
                      const SizedBox(height: 3),
                      const Text(
                        'No buyer number available',
                        style: TextStyle(
                          color: _Palette.outline,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SoftAction(
                  icon: Icons.call_outlined,
                  label: 'Call Buyer',
                  enabled: number != null,
                  reason: 'No buyer number available',
                  onTap: _callBuyer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SoftAction(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Chat Buyer',
                  enabled: chatProblem == null,
                  reason: chatProblem,
                  onTap: _chatBuyer,
                ),
              ),
            ],
          ),
          if (number != null && chatProblem != null) ...[
            const SizedBox(height: 6),
            Text(
              chatProblem,
              style: const TextStyle(
                color: _Palette.outline,
                fontSize: 11.5,
              ),
            ),
          ],
          if (_parcel.address.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _Palette.surfaceLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _Palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 15,
                        color: _Palette.mintInk,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'DROP-OFF DESTINATION',
                        style: TextStyle(
                          color: _Palette.mintInk.withAlpha(220),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _parcel.address.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _Palette.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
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

  /// Up to two initials from the buyer's real name.
  static String _initials(String name) {
    final words = name
        .split(RegExp(r'\s+'))
        .where((word) => word.trim().isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final word = words.first;
      return (word.length <= 2 ? word : word.substring(0, 2)).toUpperCase();
    }
    return '${words.first.substring(0, 1)}${words[1].substring(0, 1)}'
        .toUpperCase();
  }

  // ── Payment and item card ─────────────────────────────────────────────────
  Widget _buildPaymentCard() {
    final cod = _parcel.isCod;
    final product = _parcel.product;
    final notes = _parcel.notes.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 15,
                color: _Palette.secondary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'PAYMENT METHOD NOTICE',
                  style: TextStyle(
                    color: _Palette.secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _Palette.surfaceLow,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  cod ? 'COD' : 'PREPAID',
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              style: const TextStyle(
                color: _Palette.ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                height: 1.3,
              ),
              children: [
                TextSpan(
                  text: cod
                      ? 'Expected COD upon arrival'
                      : 'Paid online, no cash to collect',
                ),
                if (cod && _parcel.cashToCollect != null)
                  TextSpan(
                    text: ':\n${pesoLabel(_parcel.cashToCollect!)}',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            cod
                ? 'Informational notice: Prepare change or present QR upon '
                    'physical arrival at recipient door.'
                : 'Informational notice: No payment is collected at the door. '
                    'Take the photo proof after handing the parcel over.',
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 11.5,
              height: 1.45,
            ),
          ),
          if (product != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _Palette.surfaceLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _Palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ITEM DETAILS',
                    style: TextStyle(
                      color: _Palette.outline,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: product.moreLabel == null
                        ? null
                        : () => _showAllItems(product),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              product.name.trim().isEmpty
                                  ? 'Parcel items'
                                  : product.name.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _Palette.ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.3,
                              ),
                            ),
                          ),
                          if (product.moreLabel != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              product.moreLabel!,
                              style: const TextStyle(
                                color: _Palette.secondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (product.moreLabel != null) ...[
                    const SizedBox(height: 2),
                    const Text(
                      'Tap to see every item',
                      style: TextStyle(
                        color: _Palette.outline,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (product.weightKg != null)
                        _MetaChip(
                          icon: Icons.scale_outlined,
                          label: _weightLabel(product.weightKg!),
                        ),
                      if (product.category.trim().isNotEmpty)
                        _MetaChip(
                          icon: Icons.category_outlined,
                          label: product.category.trim(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _Palette.warnBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _Palette.warnBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: _Palette.warnInk,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'RIDER INSTRUCTIONS',
                        style: TextStyle(
                          color: _Palette.warnInk,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    notes,
                    style: const TextStyle(
                      color: _Palette.inkVariant,
                      fontSize: 12.5,
                      height: 1.45,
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

  static String _weightLabel(double kg) {
    final rounded = (kg * 1000).round() / 1000;
    final text = rounded
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return '$text kg';
  }

  Future<void> _showAllItems(RiderProduct product) async {
    if (product.lines.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _Palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: Text(
                  '${product.count} items in this parcel',
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  itemCount: product.lines.length,
                  separatorBuilder: (_, _) => const Divider(
                    height: 20,
                    color: _Palette.surface,
                  ),
                  itemBuilder: (_, index) {
                    final line = product.lines[index];
                    final details = [
                      if (line.category.trim().isNotEmpty) line.category,
                      if (line.weightKg != null) _weightLabel(line.weightKg!),
                      if (line.qty > 1) 'x${line.qty}',
                    ];

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.name.trim().isEmpty
                              ? 'Item ${index + 1}'
                              : line.name,
                          style: const TextStyle(
                            color: _Palette.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        if (details.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            details.join(' · '),
                            style: const TextStyle(
                              color: _Palette.outline,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Progress timeline from the real events ────────────────────────────────
  Widget _buildProgressCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.view_agenda_outlined, size: 16, color: _Palette.ink),
              SizedBox(width: 6),
              Text(
                'Progress',
                style: TextStyle(
                  color: _Palette.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _TimelineStep(
            label: 'Pick up from the seller',
            subtitle: 'Collected from the seller',
            time: _parcel.pickedUpAt,
            state: _TimelineState.done,
            chip: 'Completed',
            last: false,
          ),
          _TimelineStep(
            label: 'Drop at the station hub',
            subtitle: 'Sorted at the station',
            time: _parcel.atHubAt,
            state: _TimelineState.done,
            chip: 'Dispatched',
            last: false,
          ),
          _TimelineStep(
            label: 'Out for delivery',
            subtitle: 'En route to recipient location',
            time: _parcel.outForDeliveryAt,
            state: _TimelineState.active,
            chip: 'In Progress',
            last: false,
          ),
          _TimelineStep(
            label: 'Delivered to the buyer',
            subtitle: 'After payment collection & proof of delivery',
            time: _parcel.completedAt,
            state: _TimelineState.pending,
            chip: 'Pending',
            last: true,
          ),
        ],
      ),
    );
  }

  // ── Error, retry ──────────────────────────────────────────────────────────
  Widget _buildErrorCard(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFFFFDAD6),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.wifi_off_rounded,
              color: _Palette.error,
              size: 22,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Could not load this parcel',
            style: TextStyle(
              color: _Palette.ink,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: const TextStyle(
              color: _Palette.inkVariant,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _load,
              style: FilledButton.styleFrom(
                backgroundColor: _Palette.secondary,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ),
        ],
      ),
    );
  }

  // ── Sticky bottom actions ─────────────────────────────────────────────────
  Widget _buildBottomBar() {
    final busy = _blocked;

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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: busy ? 0.85 : 1,
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(27),
                    gradient: const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [_Palette.secondary, _Palette.forest],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40006C49),
                        blurRadius: 20,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(27),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: busy ? null : _confirmArrived,
                      child: Semantics(
                        button: true,
                        enabled: !busy,
                        label: 'Arrived at Buyer Location',
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _acting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.location_on_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _acting
                                      ? 'Saving…'
                                      : 'Arrived at Buyer Location',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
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
              SizedBox(
                height: 46,
                child: TextButton.icon(
                  onPressed: busy ? null : _confirmUnreachable,
                  style: TextButton.styleFrom(
                    foregroundColor: _Palette.outline,
                    minimumSize: const Size(0, 46),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(
                    Icons.warning_amber_rounded,
                    size: 17,
                    color: _Palette.warnInk,
                  ),
                  label: const Text('Buyer Unreachable / Reschedule Attempt'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small building blocks
// ─────────────────────────────────────────────────────────────────────────────

enum _TimelineState { done, active, pending }

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.label,
    required this.subtitle,
    required this.state,
    required this.chip,
    required this.last,
    this.time,
  });

  final String label;
  final String subtitle;
  final _TimelineState state;
  final String chip;
  final bool last;
  final DateTime? time;

  @override
  Widget build(BuildContext context) {
    final done = state == _TimelineState.done;
    final active = state == _TimelineState.active;

    final chipBg = switch (state) {
      _TimelineState.done => _Palette.surfaceLow,
      _TimelineState.active => _Palette.secondary,
      _TimelineState.pending => const Color(0xFFF1F3F1),
    };
    final chipFg = switch (state) {
      _TimelineState.done => _Palette.outline,
      _TimelineState.active => Colors.white,
      _TimelineState.pending => _Palette.outline,
    };

    return Semantics(
      label: '$label, ${active ? 'in progress' : chip}'
          '${time == null ? '' : ', ${phTimeLabel(time!)}'}',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: done
                        ? _Palette.secondary
                        : active
                        ? _Palette.mintSoft
                        : const Color(0xFFF1F3F1),
                    shape: BoxShape.circle,
                    border: active
                        ? Border.all(color: _Palette.secondary, width: 2)
                        : null,
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Colors.white,
                        )
                      : active
                      ? const Icon(
                          Icons.my_location_rounded,
                          size: 12,
                          color: _Palette.secondary,
                        )
                      : null,
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: done ? _Palette.secondary : _Palette.border,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 12 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: state == _TimelineState.pending
                                ? _Palette.outline
                                : _Palette.ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            chip,
                            style: TextStyle(
                              color: chipFg,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      [
                        if (time != null) phTimeLabel(time!),
                        subtitle,
                      ].join(' • '),
                      style: const TextStyle(
                        color: _Palette.outline,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderCircleButton extends StatelessWidget {
  const _HeaderCircleButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
              width: 44,
              height: 44,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [_Palette.forest, _Palette.forestDeep],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Semantics(
              button: true,
              label: label,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(icon, color: _Palette.mint, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (trailing != null)
                      Icon(trailing, color: Colors.white, size: 18),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SoftAction extends StatelessWidget {
  const _SoftAction({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.reason,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final String? reason;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: enabled ? label : '$label, ${reason ?? 'Not available'}',
      child: SizedBox(
        height: 48,
        child: OutlinedButton.icon(
          onPressed: enabled ? onTap : null,
          style: OutlinedButton.styleFrom(
            backgroundColor: enabled ? _Palette.mintSoft : _Palette.surfaceLow,
            foregroundColor: _Palette.mintInk,
            disabledForegroundColor: _Palette.outline,
            side: BorderSide(
              color: enabled ? const Color(0xFFBFE7D4) : _Palette.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          icon: Icon(icon, size: 17),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _Palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: _Palette.outline),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: _Palette.inkVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fades and slides one card up when the screen opens. The parent passes a
/// finished animation when "reduce motion" is on, so nothing moves.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.animation,
    required this.begin,
    required this.child,
  });

  final Animation<double> animation;
  final double begin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(
      parent: animation,
      curve: Interval(begin, (begin + 0.5).clamp(0.0, 1.0), curve: Curves.easeOutCubic),
    );

    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(curve),
        child: child,
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({this.tall = false});

  final bool tall;

  @override
  Widget build(BuildContext context) {
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: _Palette.surface,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );

    return ExcludeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: _cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(0.35, 10),
            const SizedBox(height: 10),
            bar(0.7, 14),
            if (tall) ...[
              const SizedBox(height: 8),
              bar(0.9, 10),
              const SizedBox(height: 8),
              bar(0.5, 10),
            ],
          ],
        ),
      ),
    );
  }
}
