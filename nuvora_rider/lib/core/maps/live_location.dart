import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Where the rider's own location stands right now.
enum RiderLocationStatus {
  /// Still asking the phone for a fix.
  locating,

  /// A position is available.
  ready,

  /// The rider refused this time, but can be asked again.
  permissionDenied,

  /// The rider refused for good; only the phone's settings can undo it.
  permissionDeniedForever,

  /// Location (GPS) is switched off.
  serviceOff,

  /// The phone could not produce a fix for another reason.
  unavailable,
}

/// One answer from the location service, message included so the map screen
/// can show it as it is.
class RiderLocationState {
  const RiderLocationState({
    required this.status,
    this.position,
    this.message = '',
  });

  final RiderLocationStatus status;
  final Position? position;
  final String message;

  LatLng? get point => position == null
      ? null
      : LatLng(position!.latitude, position!.longitude);

  bool get needsSettings =>
      status == RiderLocationStatus.permissionDeniedForever;
}

/// Reads the rider's live position for the route map.
///
/// Every failure is turned into a [RiderLocationState] with a message, so the
/// screen never has to catch a plugin exception to stay alive.
class RiderLocationService {
  RiderLocationService._();

  static final RiderLocationService instance = RiderLocationService._();

  static const LocationSettings _settings = LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 8,
  );

  static const LocationSettings _firstFix = LocationSettings(
    accuracy: LocationAccuracy.high,
    timeLimit: Duration(seconds: 20),
  );

  /// Asks for permission and then for one position.
  Future<RiderLocationState> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const RiderLocationState(
          status: RiderLocationStatus.serviceOff,
          message: 'Location (GPS) is off. Turn it on to see yourself on the '
              'map and get a route.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        return const RiderLocationState(
          status: RiderLocationStatus.permissionDeniedForever,
          message: 'Location is blocked for Nuvora Rider. Open your phone '
              'settings and allow location to use the route map.',
        );
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        return const RiderLocationState(
          status: RiderLocationStatus.permissionDenied,
          message: 'Nuvora Rider needs your location to show the route from '
              'where you are.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: _firstFix,
      );
      return RiderLocationState(
        status: RiderLocationStatus.ready,
        position: position,
      );
    } on TimeoutException {
      return const RiderLocationState(
        status: RiderLocationStatus.unavailable,
        message: 'Your phone could not get a GPS fix. Step outside or retry.',
      );
    } on LocationServiceDisabledException {
      return const RiderLocationState(
        status: RiderLocationStatus.serviceOff,
        message: 'Location (GPS) is off. Turn it on to see yourself on the '
            'map and get a route.',
      );
    } on PermissionDeniedException {
      return const RiderLocationState(
        status: RiderLocationStatus.permissionDenied,
        message: 'Nuvora Rider needs your location to show the route from '
            'where you are.',
      );
    } catch (_) {
      return const RiderLocationState(
        status: RiderLocationStatus.unavailable,
        message: 'Location is not available on this phone right now.',
      );
    }
  }

  /// Live position updates while the rider moves.
  Stream<Position> watch() {
    try {
      return Geolocator.getPositionStream(
        locationSettings: _settings,
      ).handleError((Object _) {});
    } catch (_) {
      return const Stream<Position>.empty();
    }
  }
}
