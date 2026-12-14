import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A driving route the rider can follow, with the road line to draw.
class RoutePath {
  const RoutePath({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  /// The road polyline, in order, from the rider to the destination.
  final List<LatLng> points;

  final double distanceMeters;
  final double durationSeconds;

  String get distanceLabel {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    final km = distanceMeters / 1000;
    return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
  }

  String get etaLabel {
    final minutes = (durationSeconds / 60).ceil();
    if (minutes <= 1) return 'under a minute';
    if (minutes < 60) return '$minutes min';

    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours hr' : '$hours hr $rest min';
  }
}

/// A route request that could not be answered, with a message safe to show.
class RouteException implements Exception {
  const RouteException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Driving directions from the public OSRM service (no API key needed), the
/// same shape of route the phone's maps app would draw.
class RouteService {
  RouteService._();

  static final RouteService instance = RouteService._();

  static const Duration _timeout = Duration(seconds: 20);

  Future<RoutePath> drivingRoute({
    required LatLng from,
    required LatLng to,
  }) async {
    final coordinates =
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/$coordinates',
      {'overview': 'full', 'geometries': 'geojson', 'steps': 'false'},
    );

    http.Response response;
    try {
      response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
    } on TimeoutException {
      throw const RouteException(
        'The route service took too long to answer. Retry when you have a '
        'stronger signal.',
      );
    } on http.ClientException {
      throw const RouteException(
        'No internet connection, so the route could not be drawn.',
      );
    }

    if (response.statusCode != 200) {
      throw const RouteException(
        'The route service is unavailable right now. Please retry.',
      );
    }

    Map<String, dynamic> body;
    try {
      body = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (_) {
      throw const RouteException('The route service sent an answer we could '
          'not read. Please retry.');
    }

    final routes = body['routes'];
    if (body['code'] != 'Ok' || routes is! List || routes.isEmpty) {
      throw const RouteException(
        'No driving route was found to this address. Try again in a moment.',
      );
    }

    final route = routes.first;
    if (route is! Map) {
      throw const RouteException('The route service sent an incomplete route.');
    }

    final geometry = route['geometry'];
    final coordinatesList = geometry is Map ? geometry['coordinates'] : null;
    if (coordinatesList is! List || coordinatesList.length < 2) {
      throw const RouteException('The route service sent an incomplete route.');
    }

    final points = <LatLng>[];
    for (final pair in coordinatesList) {
      if (pair is! List || pair.length < 2) continue;
      final longitude = double.tryParse('${pair[0]}');
      final latitude = double.tryParse('${pair[1]}');
      if (latitude == null || longitude == null) continue;
      points.add(LatLng(latitude, longitude));
    }
    if (points.length < 2) {
      throw const RouteException('The route service sent an incomplete route.');
    }

    return RoutePath(
      points: points,
      distanceMeters: _number(route['distance']),
      durationSeconds: _number(route['duration']),
    );
  }

  static double _number(dynamic value) =>
      double.tryParse(value?.toString() ?? '') ?? 0;
}
