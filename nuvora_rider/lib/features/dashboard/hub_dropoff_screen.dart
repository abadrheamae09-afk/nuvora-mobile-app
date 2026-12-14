import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/rider_api.dart';
import '../../core/data/handover_checklist.dart';
import '../../core/data/rider_work.dart';
import '../../core/maps/live_location.dart';
import '../../core/maps/navigation_launcher.dart';
import '../../core/maps/place_geocoder.dart';
import '../../core/maps/route_plan.dart';
import '../../core/maps/route_service.dart';

/// Colours taken from the rider app's redesign, kept in step with the rest of
/// the delivery screens.
class _Palette {
  static const forest = Color(0xFF143224);
  static const forestEnd = Color(0xFF0B2619);
  static const forestDeep = Color(0xFF001D10);
  static const secondary = Color(0xFF006C49);
  static const secondaryDeep = Color(0xFF005236);
  static const mint = Color(0xFF6FFBBE);
  static const mintInk = Color(0xFF005236);
  static const mintSoft = Color(0xFFDDF4E6);
  static const background = Color(0xFFF3FCF5);
  static const surfaceLow = Color(0xFFEDF6EF);
  static const surface = Color(0xFFE7F0E9);
  static const border = Color(0xFFDCE5DE);
  static const cream = Color(0xFFFBF8EF);
  static const creamBorder = Color(0xFFEDE6D2);
  static const ink = Color(0xFF151D19);
  static const inkVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const error = Color(0xFFBA1A1A);
}

/// Phase 2 of the rider's run: hand the parcel over at the Station Hub.
///
/// Every value on this screen comes from the parcel payload the Station Hub
/// already sends. The scan button only opens the existing scanner, which runs
/// the existing drop-off scan, so nothing new can move a parcel's status.
class HubDropoffScreen extends StatefulWidget {
  const HubDropoffScreen({
    super.key,
    required this.parcel,
    required this.onScan,
    required this.onRefresh,
    this.busy = false,
  });

  final RiderParcel parcel;

  /// The existing scanner + drop-off action, owned by the parcel page.
  final Future<void> Function() onScan;

  /// Asks the parcel list for a fresh copy of this parcel.
  final Future<void> Function() onRefresh;

  final bool busy;

  @override
  State<HubDropoffScreen> createState() => _HubDropoffScreenState();
}

class _HubDropoffScreenState extends State<HubDropoffScreen> {
  final _checklist = HandoverChecklistStore.instance;

  /// The real driving distance to the hub, once it could be measured.
  String? _distance;
  bool _refreshingHub = false;

  /// NEW flow: the rider only scans the parcel at the seller. The station hub
  /// scans the waybill on arrival, and this screen waits for that scan, then
  /// confirms the drop-off is complete.
  Timer? _receiptTimer;
  bool _pollingReceipts = false;
  bool _stationReceived = false;
  String _receiptHub = '';

  RiderParcel get _parcel => widget.parcel;

  /// True while the parcel is on its way to the hub and still unscanned there.
  bool get _waitingForHub =>
      !_stationReceived && _parcel.stage == RiderStage.onTheWayToHub;

  @override
  void initState() {
    super.initState();
    _checklist.load(_parcel);
    _measureDistance();

    if (_parcel.stage == RiderStage.onTheWayToHub) {
      _pollReceipts();
      _receiptTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _pollReceipts(),
      );
    }
  }

  @override
  void dispose() {
    _receiptTimer?.cancel();
    super.dispose();
  }

  /// Asks the backend whether the station hub has scanned this parcel in.
  /// Any failure is silent; the next poll simply tries again.
  Future<void> _pollReceipts() async {
    if (_pollingReceipts || _stationReceived || _parcel.tracking.isEmpty) return;
    _pollingReceipts = true;

    try {
      final rows = await RiderApi.instance.stationReceipts();
      final tracking = _parcel.tracking.trim().toLowerCase();

      for (final row in rows) {
        final code = (row['tracking'] ?? '').toString().trim().toLowerCase();
        if (code.isNotEmpty && code == tracking) {
          if (!mounted) return;
          setState(() {
            _stationReceived = true;
            _receiptHub = (row['station_hub'] ?? '').toString().trim();
            if (_receiptHub.isEmpty) {
              _receiptHub = _parcel.hub?.name ?? 'Station Hub';
            }
          });
          _receiptTimer?.cancel();
          return;
        }
      }
    } catch (_) {
      // Offline: keep waiting and retry on the next tick.
    } finally {
      _pollingReceipts = false;
    }
  }

  /// Back to the rider's home tab once the hand-over is confirmed.
  void _backToHome() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  void didUpdateWidget(covariant HubDropoffScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parcel.id != widget.parcel.id ||
        oldWidget.parcel.assignment != widget.parcel.assignment) {
      _checklist.load(_parcel);
      _distance = null;
      _measureDistance();
    }
  }

  // ── Hub contact and directions ────────────────────────────────────────────

  /// Calls the hub's own number with the same `tel:` handoff the buyer call
  /// uses. Without a number the button stays disabled with a short note.
  Future<void> _callHub() async {
    final hub = _parcel.hub;
    if (hub == null || !hub.hasPhone) return;

    final uri = Uri(scheme: 'tel', path: hub.phone.trim());
    if (!await launchUrl(uri) && mounted) {
      _snack('Could not open the phone app.');
    }
  }

  Future<void> _navigateToHub() async {
    final hub = _parcel.hub;
    if (hub == null || hub.addressLine.isEmpty) return;

    final destination = RouteDestination(
      stop: RouteStop.seller,
      name: hub.name,
      address: hub.addressLine,
    );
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

  /// The distance is shown only when the hub address and the rider's own
  /// position both resolve into a real driving route.
  Future<void> _measureDistance() async {
    final hub = _parcel.hub;
    if (hub == null || hub.addressLine.isEmpty) return;
    if (mounted) setState(() => _distance = null);

    try {
      final location = await RiderLocationService.instance.current();
      final from = location.point;
      if (from == null) return;

      final to = await PlaceGeocoder.instance.geocode(hub.addressLine);
      if (to == null) return;

      final route = await RouteService.instance.drivingRoute(from: from, to: to);
      if (!mounted) return;
      setState(() => _distance = route.distanceLabel);
    } catch (_) {
      // No distance is shown when it cannot be measured.
    }
  }

  Future<void> _retry() async {
    setState(() => _refreshingHub = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _refreshingHub = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Checklist ─────────────────────────────────────────────────────────────

  Future<void> _toggle(HandoverChecklistItem item) async {
    final problem = await _checklist.toggle(_parcel, item);
    if (!mounted || problem == null) return;
    _snack(problem);
  }

  /// The rider cannot tick an item: point them at the hub, which is the only
  /// support line this app has. No new return or dispute flow is created.
  Future<void> _reportProblem(HandoverChecklistItem item) async {
    final hub = _parcel.hub;
    final canCall = hub != null && hub.hasPhone;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Report a problem',
          style: TextStyle(
            color: _Palette.forestDeep,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Do not hand this parcel over. '
          '${canCall ? 'Call ${hub.name} and tell them what is wrong' : 'Tell your Station Hub what is wrong'} '
          'before you scan it, so the seller and the buyer are told.',
          style: const TextStyle(
            color: _Palette.inkVariant,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: TextButton.styleFrom(foregroundColor: _Palette.outline),
            child: const Text('Close'),
          ),
          if (canCall)
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _callHub();
              },
              style: FilledButton.styleFrom(
                backgroundColor: _Palette.secondary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Call hub'),
            ),
        ],
      ),
    );
  }

  Future<void> _showAllItems() async {
    final product = _parcel.product;
    if (product == null || product.lines.isEmpty) return;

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
                      if (line.weightKg != null)
                        _weightLabel(line.weightKg!),
                      if (line.qty > 1) 'x${line.qty}',
                    ];

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.name.isEmpty ? 'Item ${index + 1}' : line.name,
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

  // ── Formatting ────────────────────────────────────────────────────────────

  static String _weightLabel(double kg) {
    final rounded = (kg * 1000).round() / 1000;
    final text = rounded
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return '$text kg';
  }

  static String _peso(double value) {
    final whole = value.truncate().abs().toString();
    final grouped = StringBuffer();
    for (var index = 0; index < whole.length; index++) {
      if (index > 0 && (whole.length - index) % 3 == 0) grouped.write(',');
      grouped.write(whole[index]);
    }
    final cents = (value.abs() * 100).round() % 100;
    return '₱$grouped.${cents.toString().padLeft(2, '0')}';
  }

  /// Times are shown in Philippine time, like the rest of the rider app.
  static String _phTime(String? iso) {
    final instant = DateTime.tryParse(iso ?? '');
    if (instant == null) return '';
    final ph = instant.toUtc().add(const Duration(hours: 8));
    final hour = ph.hour % 12 == 0 ? 12 : ph.hour % 12;
    final suffix = ph.hour < 12 ? 'AM' : 'PM';
    return '$hour:${ph.minute.toString().padLeft(2, '0')} $suffix';
  }

  static bool _reduceMotion(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (media == null) return false;
    return media.disableAnimations || media.accessibleNavigation;
  }

  // ── Screen ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reduceMotion = _reduceMotion(context);

    if (_stationReceived) {
      return _buildCompletionScreen();
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: AnimatedBuilder(
          animation: _checklist,
          builder: (context, _) {
            final state = _checklist.stateFor(_parcel);

            return ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildHeader(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_parcel.tracking.isEmpty)
                        _buildMissingCard(
                          title: 'This parcel has no waybill number yet',
                          message:
                              'Your Station Hub has not attached a waybill to '
                              'this parcel. Pull the list again before you scan.',
                        )
                      else
                        _Reveal(
                          enabled: !reduceMotion,
                          delay: 0.05,
                          child: _buildStationCard(),
                        ),
                      const SizedBox(height: 16),
                      _Reveal(
                        enabled: !reduceMotion,
                        delay: 0.16,
                        child: _buildParcelCard(),
                      ),
                      const SizedBox(height: 16),
                      _Reveal(
                        enabled: !reduceMotion,
                        delay: 0.28,
                        child: _buildChecklistCard(state),
                      ),
                      const SizedBox(height: 14),
                      _Reveal(
                        enabled: !reduceMotion,
                        delay: 0.36,
                        child: _buildSafetyNote(),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: _checklist,
          builder: (context, _) {
            final state = _checklist.stateFor(_parcel);
            return _buildBottomBar(state);
          },
        ),
      ),
    );
  }

  // ── Dark green curved header ──────────────────────────────────────────────
  Widget _buildHeader() {
    final topInset = MediaQuery.of(context).padding.top;
    final statusText = _waitingForHub
        ? 'Waiting for ${_parcel.hub?.name ?? 'Station Hub'}'
        : _parcel.statusLabel.trim().isNotEmpty
            ? _parcel.statusLabel.trim()
            : riderStageBadge(_parcel.stage);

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
      child: Stack(
        children: [
          const Positioned(
            right: -56,
            top: -56,
            child: _Ring(size: 200, alpha: 13),
          ),
          const Positioned(
            right: -20,
            top: -20,
            child: _Ring(size: 128, alpha: 26),
          ),
          const Positioned(
            left: 80,
            bottom: -120,
            child: _Glow(size: 240, color: Color(0x146FFBBE)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _circleButton(
                      icon: Icons.arrow_back_rounded,
                      label: 'Back',
                      onTap: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _Palette.mint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: _Palette.secondaryDeep,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  statusText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _Palette.mintInk,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Keeps the pill centred, like the redesign's three-slot
                    // row. This app has no support screen to open yet.
                    const SizedBox(width: 48, height: 48),
                  ],
                ),
                const SizedBox(height: 18),
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PHASE 2 OF 3: STATION INTAKE & SORTING',
                        style: TextStyle(
                          color: Color(0xFF7B9B88),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Drop Off to Hub',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1.2,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Hand over the parcel and scan the hub\'s receiving QR.',
                        style: TextStyle(
                          color: Color(0xFFADCEBA),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.35,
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

  Widget _circleButton({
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
              width: 48,
              height: 48,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  // ── Target station ────────────────────────────────────────────────────────
  Widget _buildStationCard() {
    final hub = _parcel.hub;

    if (hub == null) {
      if (_refreshingHub) return const _CardSkeleton(rows: 3);

      return _buildMissingCard(
        title: 'The target station is not available yet',
        message:
            'This parcel has no Station Hub attached in the data. Retry to '
            'fetch it again.',
        onRetry: _retry,
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _Palette.mintSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.hub_outlined,
                  color: _Palette.secondary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'TARGET STATION',
                  style: TextStyle(
                    color: _Palette.outline,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              if (hub.hasStatus)
                _statusChip(active: hub.isActive, label: hub.isActive ? 'Active now' : 'Closed'),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hub.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _Palette.ink,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -0.3,
            ),
          ),
          if (hub.addressLine.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _Palette.surfaceLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _Palette.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: _Palette.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Hub address',
                          style: TextStyle(
                            color: _Palette.outline,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hub.addressLine,
                          style: const TextStyle(
                            color: _Palette.ink,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (hub.hasManager) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: _Palette.surfaceLow,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.badge_outlined,
                    size: 18,
                    color: _Palette.secondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hub.manager,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _Palette.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Text(
                        'Station manager',
                        style: TextStyle(
                          color: _Palette.outline,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: hub.hasPhone ? _callHub : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _Palette.ink,
                    backgroundColor: _Palette.surfaceLow,
                    side: const BorderSide(color: _Palette.border),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(
                    Icons.call_outlined,
                    size: 18,
                    color: _Palette.secondary,
                  ),
                  label: const Text('Contact Hub'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: hub.addressLine.isEmpty ? null : _navigateToHub,
                  style: FilledButton.styleFrom(
                    backgroundColor: _Palette.forest,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _Palette.surface,
                    disabledForegroundColor: _Palette.outline,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.near_me_outlined, size: 18),
                  label: Text(
                    _distance == null ? 'Navigate' : 'Navigate · $_distance',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          if (!hub.hasPhone) ...[
            const SizedBox(height: 8),
            const _Hint(
              icon: Icons.info_outline_rounded,
              text: 'No hub phone number is saved yet, so calling is off.',
            ),
          ],
          if (hub.addressLine.isEmpty) ...[
            const SizedBox(height: 8),
            const _Hint(
              icon: Icons.info_outline_rounded,
              text: 'No hub address is saved yet, so navigation is off.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip({required bool active, required String label}) {
    final fg = active ? _Palette.secondaryDeep : _Palette.outline;
    final bg = active ? _Palette.mintSoft : _Palette.surface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ── Parcel details ────────────────────────────────────────────────────────
  Widget _buildParcelCard() {
    final product = _parcel.product;
    final hub = _parcel.hub;
    final title = product != null && product.hasName
        ? product.name
        : _parcel.items;
    final more = product?.moreLabel;

    final typeAndWeight = _typeAndWeight(product);
    final routeArea = hub == null
        ? ''
        : (hub.municipality.trim().isNotEmpty
              ? hub.municipality.trim()
              : hub.address.trim());

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Text(
                  'CONSIGNMENT SPECS',
                  style: TextStyle(
                    color: _Palette.outline,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Flexible keeps a long waybill number from pushing the row
              // wider than the phone; the number simply ends in an ellipsis.
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _Palette.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'AWB',
                        style: TextStyle(
                          color: _Palette.outline,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _parcel.tracking,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _Palette.ink,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (title.trim().isNotEmpty)
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _Palette.ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.25,
                letterSpacing: -0.2,
              ),
            ),
          if (more != null) ...[
            const SizedBox(height: 6),
            Semantics(
              button: true,
              label: '$more. Show all items',
              child: Material(
                color: _Palette.surfaceLow,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _showAllItems,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      more,
                      style: const TextStyle(
                        color: _Palette.secondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (typeAndWeight != null || routeArea.isNotEmpty) ...[
            const SizedBox(height: 14),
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
                  if (typeAndWeight != null)
                    _iconRow(
                      icon: Icons.scale_outlined,
                      label: 'Type & Weight',
                      value: typeAndWeight,
                    ),
                  if (typeAndWeight != null && routeArea.isNotEmpty)
                    const SizedBox(height: 10),
                  if (routeArea.isNotEmpty)
                    _iconRow(
                      icon: Icons.route_outlined,
                      label: 'Destination Hub Route',
                      value: routeArea,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildFinancialBox(),
        ],
      ),
    );
  }

  Widget _iconRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: _Palette.secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _Palette.outline,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: const TextStyle(
                  color: _Palette.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// `Apparel (0.65 kg)` from the product's own category and weight. Either
  /// half is left out when the order has no value for it.
  String? _typeAndWeight(RiderProduct? product) {
    if (product == null) return null;

    final category = product.category.trim();
    final weight = product.weightKg;

    if (category.isEmpty && weight == null) return null;
    if (weight == null) return category;
    if (category.isEmpty) return _weightLabel(weight);
    return '$category (${_weightLabel(weight)})';
  }

  Widget _buildFinancialBox() {
    final cash = _parcel.codAmount;
    final isCod = cash != null && cash > 0;
    final statusText = _parcel.statusLabel.trim().isNotEmpty
        ? _parcel.statusLabel.trim()
        : riderStageBadge(_parcel.stage);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _Palette.cream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _Palette.creamBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _Palette.creamBorder),
            ),
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              size: 19,
              color: _Palette.secondary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Financial Transit Status',
                  style: TextStyle(
                    color: _Palette.outline,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isCod ? 'COD Parcel · ${_peso(cash)}' : 'Prepaid',
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _Palette.creamBorder),
              ),
              child: Text(
                statusText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _Palette.inkVariant,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Handover seal & bin checklist ─────────────────────────────────────────
  Widget _buildChecklistCard(HandoverChecklistState state) {
    final loading = _checklist.isLoading(_parcel) && !_checklist.hasLoaded(_parcel);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'HANDOVER SEAL & BIN CHECKLIST',
                  style: TextStyle(
                    color: _Palette.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${state.done} of ${HandoverChecklistItem.values.length} Done',
                style: const TextStyle(
                  color: _Palette.secondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (loading)
            const _ChecklistSkeleton()
          else
            for (var index = 0;
                index < HandoverChecklistItem.values.length;
                index++) ...[
              _ChecklistTile(
                item: HandoverChecklistItem.values[index],
                checked: state.isChecked(HandoverChecklistItem.values[index]),
                checkedAt: _phTime(
                  state.checkedAt(HandoverChecklistItem.values[index]),
                ),
                onToggle: () => _toggle(HandoverChecklistItem.values[index]),
                onReport: () =>
                    _reportProblem(HandoverChecklistItem.values[index]),
              ),
              if (index < HandoverChecklistItem.values.length - 1)
                const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _buildSafetyNote() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _Palette.surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _Palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              size: 13,
              color: _Palette.secondary,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Make sure the tamper-evident seal is unbroken and matches the '
              'waybill before handing over the parcel.',
              style: TextStyle(
                color: _Palette.inkVariant,
                fontSize: 11.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Confirmation shown the moment the station hub scans the waybill.
  Widget _buildCompletionScreen() {
    final hub = _receiptHub.isNotEmpty
        ? _receiptHub
        : (_parcel.hub?.name ?? 'Station Hub');

    return Scaffold(
      backgroundColor: _Palette.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(
                    color: _Palette.mintSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.verified_rounded,
                      size: 48, color: _Palette.secondary),
                ),
                const SizedBox(height: 22),
                Text(
                  'Delivery complete',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _Palette.forestDeep,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '$hub scanned this parcel. Your drop-off is confirmed.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _Palette.inkVariant,
                    fontSize: 14,
                    height: 1.55,
                  ),
                ),
                if (_parcel.tracking.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _parcel.tracking,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _Palette.outline,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    onPressed: _backToHome,
                    style: FilledButton.styleFrom(
                      backgroundColor: _Palette.secondary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Back to Home',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Shown while the rider waits for the station hub to scan the parcel.
  Widget _buildWaitingBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              const Icon(Icons.hourglass_top_rounded,
                  size: 22, color: _Palette.secondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Waiting for ${_parcel.hub?.name ?? 'the Station Hub'} to scan this parcel',
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Check again',
                onPressed: _refreshHubStatus,
                icon: const Icon(Icons.refresh_rounded,
                    color: _Palette.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refreshHubStatus() async {
    await _pollReceipts();
    if (!mounted) return;
    _snack(_stationReceived
        ? 'The station hub has scanned this parcel.'
        : 'Not scanned by the station hub yet.');
  }

  // ── Sticky scan bar ───────────────────────────────────────────────────────
  Widget _buildBottomBar(HandoverChecklistState state) {
    if (_waitingForHub) return _buildWaitingBar();

    final ready = state.isComplete && _parcel.tracking.isNotEmpty;
    final busy = widget.busy;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1F143224),
            blurRadius: 26,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!ready)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Complete the checklist to continue',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _Palette.outline,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Semantics(
                button: true,
                enabled: ready && !busy,
                label: ready
                    ? 'Scan the hub receiving QR and drop off this parcel'
                    : 'Scan the hub receiving QR. Complete the checklist to continue',
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ready ? 1 : 0),
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOut,
                  builder: (context, value, child) {
                    final blended = Color.lerp(
                      _Palette.surface,
                      _Palette.secondary,
                      value,
                    )!;
                    return Container(
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: blended,
                        boxShadow: value <= 0
                            ? null
                            : [
                                BoxShadow(
                                  color: _Palette.secondary.withValues(
                                    alpha: 0.28 * value,
                                  ),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                      ),
                      child: child,
                    );
                  },
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: ready && !busy ? widget.onScan : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            if (busy)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            else
                              Icon(
                                Icons.qr_code_scanner_rounded,
                                size: 22,
                                color: ready
                                    ? _Palette.mint
                                    : _Palette.outline,
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                busy
                                    ? 'Saving…'
                                    : 'Scan Hub Receiving QR & Drop-off',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ready
                                      ? Colors.white
                                      : _Palette.outline,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                              color: ready ? Colors.white : _Palette.outline,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Shared bits ───────────────────────────────────────────────────────────
  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: _Palette.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D143224),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );

  Widget _buildMissingCard({
    required String title,
    required String message,
    VoidCallback? onRetry,
  }) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: _Palette.surfaceLow,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  color: _Palette.outline,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: const TextStyle(
              color: _Palette.inkVariant,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(
                foregroundColor: _Palette.secondary,
                side: const BorderSide(color: _Palette.border),
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small widgets
// ─────────────────────────────────────────────────────────────────────────────

/// One tappable checklist item with its tick animation.
class _ChecklistTile extends StatelessWidget {
  const _ChecklistTile({
    required this.item,
    required this.checked,
    required this.checkedAt,
    required this.onToggle,
    required this.onReport,
  });

  final HandoverChecklistItem item;
  final bool checked;
  final String checkedAt;
  final VoidCallback onToggle;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: checked,
      button: true,
      label: '${item.label}, ${checked ? 'checked' : 'not checked'}',
      excludeSemantics: true,
      onTap: onToggle,
      child: Container(
        decoration: BoxDecoration(
          color: checked ? _Palette.mintSoft.withAlpha(120) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: checked ? _Palette.secondary.withAlpha(90) : _Palette.border,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        curve: Curves.easeOut,
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: checked ? _Palette.secondary : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: checked
                                ? _Palette.secondary
                                : _Palette.outline,
                            width: 1.6,
                          ),
                        ),
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 170),
                          curve: Curves.easeOutBack,
                          scale: checked ? 1 : 0,
                          child: const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            color: checked
                                ? _Palette.ink
                                : _Palette.inkVariant,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        checked
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 18,
                        color: checked
                            ? _Palette.secondary
                            : _Palette.border,
                      ),
                    ],
                  ),
                  if (!checked)
                    Padding(
                      padding: const EdgeInsets.only(left: 34, top: 2),
                      child: InkWell(
                        onTap: onReport,
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 4,
                          ),
                          child: Text(
                            'Report a problem',
                            style: TextStyle(
                              color: _Palette.error,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (checked && checkedAt.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 34, top: 2),
                      child: Text(
                        'Checked at $checkedAt',
                        style: const TextStyle(
                          color: _Palette.outline,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Placeholder rows while the checklist is being read from the hub.
class _ChecklistSkeleton extends StatelessWidget {
  const _ChecklistSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var index = 0; index < 3; index++) ...[
          Container(
            height: 52,
            decoration: BoxDecoration(
              color: _Palette.surfaceLow,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          if (index < 2) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// Placeholder card while a missing station is fetched again.
class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton({this.rows = 3});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _Palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < rows; index++) ...[
            Container(
              height: index == 0 ? 40 : 16,
              width: index == 0
                  ? 40
                  : (index == 1 ? double.infinity : 160),
              decoration: BoxDecoration(
                color: _Palette.surfaceLow,
                borderRadius: BorderRadius.circular(index == 0 ? 12 : 8),
              ),
            ),
            if (index < rows - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// Slides a card up when the screen opens. Skipped when reduce motion is on.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.child,
    required this.enabled,
    this.delay = 0,
  });

  final Widget child;
  final bool enabled;
  final double delay;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Interval(delay, 1, curve: Curves.easeOutCubic),
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 20 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: _Palette.outline),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ),
      ],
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
