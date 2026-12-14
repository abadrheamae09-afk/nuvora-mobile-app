import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'route_plan.dart';

/// Hands the rider to the phone's maps app for one destination.
///
/// Google Maps is tried first (turn-by-turn with the driving profile), then the
/// platform's own maps app, so a phone without Google Maps still navigates.
class NavigationLauncher {
  NavigationLauncher._();

  /// Opens turn-by-turn driving directions to [destination].
  ///
  /// [point] is used when the pin is already known; otherwise the address is
  /// used, so navigation still works when geocoding was not possible.
  static Future<bool> startNavigation(
    RouteDestination destination, {
    LatLng? point,
  }) async {
    final uris = <Uri>[];

    if (point != null) {
      final coordinates = '${point.latitude},${point.longitude}';
      uris.add(
        Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$coordinates'
          '&travelmode=driving',
        ),
      );
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        // Google Maps' own turn-by-turn intent, when the app is installed.
        uris.add(Uri.parse('google.navigation:q=$coordinates'));
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        uris.add(Uri.parse('maps://?daddr=$coordinates&dirflg=d'));
      }
      uris.add(Uri.parse('geo:$coordinates?q=$coordinates'));
    }

    final query = destination.trimmedAddress.isNotEmpty
        ? destination.trimmedAddress
        : destination.safeName;
    if (query.isNotEmpty) {
      uris.add(
        Uri.parse(
          'https://www.google.com/maps/dir/?api=1'
          '&destination=${Uri.encodeComponent(query)}&travelmode=driving',
        ),
      );
    }

    return _openFirst(uris);
  }

  static Future<bool> _openFirst(List<Uri> uris) async {
    for (final uri in uris) {
      try {
        final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (opened) return true;
      } catch (_) {
        // Try the next maps scheme.
      }
    }
    return false;
  }
}
