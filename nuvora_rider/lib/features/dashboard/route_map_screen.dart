import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/data/rider_work.dart';
import '../../core/maps/live_location.dart';
import '../../core/maps/navigation_launcher.dart';
import '../../core/maps/place_geocoder.dart';
import '../../core/maps/route_plan.dart';
import '../../core/maps/route_service.dart';
import '../../theme/app_colors.dart';

/// Map screen for one parcel.
///
/// The destination is never chosen by the rider: [getDestinationByStatus] reads
/// the order status, so before pickup the rider is routed to the seller and
/// after pickup to the buyer. The rider's live position, that destination pin
/// and the driving route are all drawn on the same map.
class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({super.key, required this.parcel});

  final RiderParcel parcel;

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  /// Kept clear of the status chips, so the rider and the destination pin
  /// always fit inside the visible part of the map.
  static const _mapPadding = EdgeInsets.fromLTRB(48, 80, 48, 40);

  final MapController _map = MapController();

  late RiderParcel _parcel;
  late RoutePlan _plan;

  RiderLocationState _location = const RiderLocationState(
    status: RiderLocationStatus.locating,
  );
  LatLng? _riderPoint;
  LatLng? _destinationPoint;
  RoutePath? _path;

  String? _error;
  bool _loadingRoute = false;

  StreamSubscription<Position>? _positionSub;
  LatLng? _routeOrigin;
  DateTime _lastRouteAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _firstFitDone = false;

  @override
  void initState() {
    super.initState();
    _parcel = widget.parcel;
    _plan = getDestinationByStatus(_parcel);

    RiderWorkStore.instance.addListener(_onWorkChanged);
    _bootstrap();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    RiderWorkStore.instance.removeListener(_onWorkChanged);
    _map.dispose();
    super.dispose();
  }

  // ── Status → destination ──────────────────────────────────────────────────

  /// Keeps the map on the parcel's current status, so marking the parcel as
  /// picked up moves the pin and the route from the seller to the buyer
  /// without the rider leaving the screen.
  void _onWorkChanged() {
    if (!mounted) return;

    final updated = RiderWorkStore.instance.find(_parcel.tracking);
    if (updated == null) return;

    final next = getDestinationByStatus(updated);
    final changed =
        next.destination?.stop != _plan.destination?.stop ||
        next.destination?.address != _plan.destination?.address ||
        next.blockedFor != _plan.blockedFor;

    setState(() {
      _parcel = updated;
      _plan = next;
    });

    if (!changed) return;

    setState(() {
      _destinationPoint = null;
      _path = null;
      _error = null;
    });

    if (!next.hasDestination) return;
    unawaited(_loadDestinationAndRoute());
  }

  // ── Loading ───────────────────────────────────────────────────────────────

  Future<void> _bootstrap() async {
    // Ask the Station Hub for the latest status before drawing, so the pin is
    // never one scan behind.
    unawaited(RiderWorkStore.instance.refreshParcels());

    await _locate();
    if (!mounted || !_plan.hasDestination) return;
    await _loadDestinationAndRoute();
  }

  Future<void> _locate() async {
    setState(() {
      _location = const RiderLocationState(
        status: RiderLocationStatus.locating,
      );
    });

    final state = await RiderLocationService.instance.current();
    if (!mounted) return;

    setState(() {
      _location = state;
      if (state.point != null) _riderPoint = state.point;
    });

    if (state.status == RiderLocationStatus.ready) {
      _watchPosition();
    }
  }

  void _watchPosition() {
    if (_positionSub != null) return;
    _positionSub = RiderLocationService.instance.watch().listen(_onPosition);
  }

  void _onPosition(Position position) {
    if (!mounted) return;

    final point = LatLng(position.latitude, position.longitude);
    setState(() {
      _riderPoint = point;
      if (_location.status != RiderLocationStatus.ready) {
        _location = RiderLocationState(
          status: RiderLocationStatus.ready,
          position: position,
        );
      }
    });

    if (!_firstFitDone) _fitCamera();
    _maybeRefreshRoute(point);
  }

  Future<void> _loadDestinationAndRoute() async {
    await _loadDestination();
    if (!mounted || _destinationPoint == null) return;
    await _fetchRoute();
  }

  Future<void> _loadDestination() async {
    final destination = _plan.destination;
    if (destination == null) return;

    if (!destination.hasCoordinates && destination.trimmedAddress.isEmpty) {
      setState(() {
        _error =
            'This parcel has no ${destination.label.toLowerCase()} address, so '
            'its pin cannot be placed on the map.';
      });
      return;
    }

    final point = await PlaceGeocoder.instance.resolve(destination);
    if (!mounted) return;

    if (point == null) {
      setState(() {
        _error =
            'We could not find the ${destination.label.toLowerCase()} address '
            'on the map. Check your connection and retry.';
      });
      return;
    }

    setState(() {
      _destinationPoint = point;
      _error = null;
    });
    _fitCamera();
  }

  Future<void> _fetchRoute() async {
    final from = _riderPoint;
    final to = _destinationPoint;
    if (from == null || to == null || _loadingRoute) return;

    setState(() {
      _loadingRoute = true;
      _error = null;
    });

    try {
      final path = await RouteService.instance.drivingRoute(from: from, to: to);
      if (!mounted) return;
      setState(() {
        _path = path;
        _routeOrigin = from;
        _lastRouteAt = DateTime.now();
      });
      _fitCamera();
    } on RouteException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load the route. Check your internet and retry.';
        });
      }
    } finally {
      if (mounted) setState(() => _loadingRoute = false);
    }
  }

  /// Re-routes when the rider has moved far enough from the last route start,
  /// or has drifted away from the drawn road line.
  void _maybeRefreshRoute(LatLng point) {
    if (_loadingRoute || _destinationPoint == null) return;

    final origin = _routeOrigin;
    if (origin == null) {
      unawaited(_fetchRoute());
      return;
    }

    if (DateTime.now().difference(_lastRouteAt) < const Duration(seconds: 20)) {
      return;
    }

    const distance = Distance();
    final movedMeters = distance.as(LengthUnit.Meter, origin, point);
    final offCourse = _path != null && _distanceToRoute(point) > 150;

    if (movedMeters > 250 || offCourse) {
      unawaited(_fetchRoute());
    }
  }

  double _distanceToRoute(LatLng point) {
    final points = _path?.points;
    if (points == null || points.isEmpty) return 0;

    const distance = Distance();
    var nearest = double.infinity;
    for (final routePoint in points) {
      final meters = distance.as(LengthUnit.Meter, routePoint, point);
      if (meters < nearest) nearest = meters;
    }
    return nearest;
  }

  // ── Camera ────────────────────────────────────────────────────────────────

  /// Keeps the rider and the destination on screen together.
  void _fitCamera() {
    final points = <LatLng>[?_riderPoint, ?_destinationPoint];
    if (points.isEmpty) return;

    _firstFitDone = true;
    final fit = CameraFit.coordinates(
      coordinates: points,
      padding: _mapPadding,
      maxZoom: 16,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _map.fitCamera(fit);
      } catch (_) {
        // The map is not laid out yet; the next position update retries.
        _firstFitDone = false;
      }
    });
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _retry() async {
    setState(() {
      _error = null;
      _destinationPoint = null;
      _path = null;
    });

    if (_location.status != RiderLocationStatus.ready) {
      await _locate();
    }
    if (!mounted || !_plan.hasDestination) return;
    await _loadDestinationAndRoute();
  }

  Future<void> _allowLocation() async {
    await _retry();
  }

  Future<void> _openSettings() async {
    await openAppSettings();
  }

  Future<void> _openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }

  Future<void> _openNavigation() async {
    final destination = _plan.destination;
    if (destination == null) {
      _snack(_plan.message);
      return;
    }

    final opened = await NavigationLauncher.startNavigation(
      destination,
      point: _destinationPoint,
    );
    if (!opened && mounted) {
      _snack('Could not open your maps app. Check that a maps app is installed.');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Tapping a pin shows its name, address and distance.
  void _showPin(String title, String name, String address, String distance) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                address.trim().isEmpty ? 'No address on this order.' : address,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.straighten_rounded,
                    size: 16,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    distance,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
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
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            _buildHeader(context),
            Expanded(child: _buildMapArea()),
            // Docked under the map, so it never covers the pins on a small or
            // landscape screen, and still reads as the map's route card.
            _buildBottomCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final destination = _plan.destination;

    final subtitle = !_plan.hasDestination
        ? 'No route for this parcel'
        : destination == null
        ? 'Route'
        : 'Heading to the ${destination.label.toLowerCase()} · '
              '${destination.safeName}';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(8, topInset + 6, 16, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.headerBottom, AppColors.headerTop],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(26),
          bottomRight: Radius.circular(26),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Route',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xD9FFFFFF),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(40),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _parcel.tracking,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapArea() {
    return Stack(
      children: [
        Positioned.fill(child: _buildMap()),
        Positioned(left: 12, right: 12, top: 12, child: _buildStatusChips()),
        Positioned(right: 12, bottom: 12, child: _buildRecenterButton()),
        const Positioned(left: 12, bottom: 10, child: _Attribution()),
      ],
    );
  }

  Widget _buildMap() {
    final destination = _plan.destination;
    final destinationPoint = _destinationPoint;
    final riderPoint = _riderPoint;
    final path = _path;

    return FlutterMap(
      mapController: _map,
      options: const MapOptions(
        initialCenter: LatLng(12.8797, 121.7740),
        initialZoom: 5.5,
        minZoom: 3,
        maxZoom: 18,
        backgroundColor: Color(0xFFE3EBE5),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.nuvora.rider',
        ),
        if (path != null)
          PolylineLayer(
            polylines: [
              Polyline(
                points: path.points,
                strokeWidth: 9,
                color: Colors.white.withAlpha(210),
              ),
              Polyline(
                points: path.points,
                strokeWidth: 5,
                color: AppColors.primaryDark,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (riderPoint != null)
              Marker(
                point: riderPoint,
                width: 46,
                height: 46,
                child: GestureDetector(
                  onTap: () => _showPin(
                    'Your location',
                    'You',
                    'Live GPS position',
                    _riderDistanceLabel(),
                  ),
                  child: const _RiderDot(),
                ),
              ),
            if (destination != null && destinationPoint != null)
              Marker(
                point: destinationPoint,
                width: 84,
                height: 92,
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  onTap: () => _showPin(
                    destination.isSeller ? 'Seller pin' : 'Buyer pin',
                    destination.safeName,
                    destination.trimmedAddress,
                    _destinationDistanceLabel(destinationPoint),
                  ),
                  child: _DestinationPin(destination: destination),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatusChips() {
    return Row(
      children: [
        _Chip(
          icon: _plan.destination?.isSeller == true
              ? Icons.storefront_outlined
              : Icons.home_outlined,
          label: !_plan.hasDestination
              ? riderStageBadge(_parcel.stage)
              : 'To ${_plan.destination!.label.toLowerCase()}',
          background: Colors.white,
          foreground: AppColors.primaryDeep,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: _Chip(
            icon: Icons.timeline_rounded,
            label: riderStageBadge(_parcel.stage),
            background: AppColors.primaryDeep.withAlpha(230),
            foreground: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildRecenterButton() {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _fitCamera,
        child: const SizedBox(
          width: 46,
          height: 46,
          child: Icon(
            Icons.center_focus_strong_rounded,
            color: AppColors.primaryDark,
            size: 22,
          ),
        ),
      ),
    );
  }

  Widget _buildBottomCard() {
    final destination = _plan.destination;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: ConstrainedBox(
        // Landscape and short phones scroll the card instead of covering the
        // whole map with it.
        constraints: BoxConstraints(
          maxHeight: math.min(240, MediaQuery.sizeOf(context).height * 0.46),
        ),
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A064E3B),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: !_plan.hasDestination
            ? _buildMessage(
                icon: Icons.check_circle_outline_rounded,
                message: _plan.message,
              )
            : _error != null
            ? _buildMessage(
                icon: Icons.wifi_off_rounded,
                message: _error!,
                action: TextButton.icon(
                  onPressed: _retry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              )
            : _riderPoint == null
            ? _buildLocationMessage()
            : _destinationPoint == null
            ? _buildMessage(
                icon: Icons.location_searching_rounded,
                message:
                    'Finding the ${destination!.label.toLowerCase()} pin…',
                leadingProgress: true,
              )
            : _buildDestination(destination!),
          ),
        ),
      ),
    );
  }

  Widget _buildDestination(RouteDestination destination) {
    final path = _path;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: destination.isSeller
                    ? AppColors.mint
                    : AppColors.blueSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                destination.isSeller
                    ? Icons.store_mall_directory_outlined
                    : Icons.home_outlined,
                size: 20,
                color: destination.isSeller
                    ? AppColors.primaryDark
                    : AppColors.blue,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Heading to ${destination.label.toLowerCase()}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  Text(
                    destination.safeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (_loadingRoute)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
          ],
        ),
        if (destination.trimmedAddress.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            destination.trimmedAddress,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            _Metric(
              value: path?.distanceLabel ?? '—',
              label: 'Distance',
            ),
            const SizedBox(width: 18),
            _Metric(value: path?.etaLabel ?? '—', label: 'ETA'),
            const Spacer(),
            FilledButton.icon(
              onPressed: _openNavigation,
              icon: const Icon(Icons.navigation_rounded, size: 18),
              label: const Text('Navigate'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLocationMessage() {
    final status = _location.status;

    if (status == RiderLocationStatus.locating) {
      return _buildMessage(
        icon: Icons.my_location_rounded,
        message: 'Finding your location…',
        leadingProgress: true,
      );
    }

    final needsSettings = status == RiderLocationStatus.permissionDeniedForever;
    final gpsOff = status == RiderLocationStatus.serviceOff;

    final action = gpsOff
        ? TextButton.icon(
            onPressed: _openLocationSettings,
            icon: const Icon(Icons.settings_rounded, size: 18),
            label: const Text('Turn on GPS'),
          )
        : needsSettings
        ? TextButton.icon(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_rounded, size: 18),
            label: const Text('Open settings'),
          )
        : TextButton.icon(
            onPressed: _allowLocation,
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Allow location'),
          );

    return _buildMessage(
      icon: gpsOff
          ? Icons.location_off_rounded
          : (needsSettings ? Icons.lock_outline_rounded : Icons.my_location_rounded),
      message: _location.message.isEmpty
          ? 'Nuvora Rider needs your location to draw the route.'
          : _location.message,
      action: action,
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String message,
    Widget? action,
    bool leadingProgress = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leadingProgress)
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          )
        else
          Icon(icon, size: 22, color: AppColors.primaryDark),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              if (action != null)
                Align(alignment: Alignment.centerLeft, child: action),
            ],
          ),
        ),
      ],
    );
  }

  // ── Distance labels for the pin sheets ────────────────────────────────────

  String _riderDistanceLabel() {
    final path = _path;
    if (path != null) return '${path.distanceLabel} to the destination';
    return 'Your live position';
  }

  String _destinationDistanceLabel(LatLng destinationPoint) {
    final path = _path;
    if (path != null) {
      return '${path.distanceLabel} by road · about ${path.etaLabel}';
    }

    final from = _riderPoint;
    if (from == null) return 'Distance unavailable';

    const distance = Distance();
    final meters = distance.as(LengthUnit.Meter, from, destinationPoint);
    return '${(meters / 1000).toStringAsFixed(meters < 1000 ? 2 : 1)} km '
        'in a straight line';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small widgets
// ─────────────────────────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: AppColors.primaryDeep,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
        ),
      ],
    );
  }
}

/// The rider's own position: a blue dot with a white ring.
class _RiderDot extends StatelessWidget {
  const _RiderDot();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: AppColors.blue,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 8),
          ],
        ),
      ),
    );
  }
}

/// The destination pin: a store for the seller, a home for the buyer, with the
/// name printed above it so the rider always knows where they are going.
class _DestinationPin extends StatelessWidget {
  const _DestinationPin({required this.destination});

  final RouteDestination destination;

  @override
  Widget build(BuildContext context) {
    final color = destination.isSeller ? AppColors.primaryDark : AppColors.blue;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          constraints: const BoxConstraints(maxWidth: 84),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 6),
            ],
          ),
          child: Text(
            destination.safeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x40000000), blurRadius: 8),
            ],
          ),
          child: Icon(
            destination.isSeller
                ? Icons.storefront_rounded
                : Icons.home_rounded,
            size: 16,
            color: Colors.white,
          ),
        ),
        CustomPaint(
          size: const Size(12, 7),
          painter: _PinTail(color: color),
        ),
      ],
    );
  }
}

class _PinTail extends CustomPainter {
  const _PinTail({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PinTail oldDelegate) =>
      oldDelegate.color != color;
}

/// OpenStreetMap's licence requires the map data to be credited.
class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(200),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Text(
          '© OpenStreetMap',
          style: TextStyle(color: AppColors.muted, fontSize: 9),
        ),
      ),
    );
  }
}
