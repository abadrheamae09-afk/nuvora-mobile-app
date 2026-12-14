import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'route_plan.dart';

/// Turns the address text the rider API already sends into a map point.
///
/// The order payload has no latitude/longitude columns in the database, so a
/// destination's coordinates are used when the payload happens to carry them
/// and its real address is geocoded otherwise. Lookups go to OpenStreetMap's
/// Nominatim service, which needs no API key, and each address is cached on the
/// phone so the same parcel never asks twice.
class PlaceGeocoder {
  PlaceGeocoder._();

  static final PlaceGeocoder instance = PlaceGeocoder._();

  static const String _cachePrefix = 'rider_geo:';
  static const String _userAgent = 'NuvoraRider/1.0 (rider route map)';

  /// Nominatim allows one request a second, so lookups are queued.
  static const Duration _minGap = Duration(milliseconds: 1100);
  static const Duration _timeout = Duration(seconds: 12);

  final Map<String, LatLng> _memory = {};

  Future<void> _chain = Future<void>.value();
  DateTime _lastCall = DateTime.fromMillisecondsSinceEpoch(0);

  /// The point to drop on the map for [destination].
  ///
  /// Returns null when the seller or buyer has neither coordinates nor an
  /// address that can be found, so the screen can show a friendly message.
  Future<LatLng?> resolve(RouteDestination destination) async {
    if (destination.hasCoordinates) {
      return LatLng(destination.latitude!, destination.longitude!);
    }
    return geocode(destination.trimmedAddress);
  }

  /// Geocodes one address, using the on-device cache when it has it.
  Future<LatLng?> geocode(String address) async {
    final query = address.trim();
    if (query.isEmpty) return null;

    final key = _cachePrefix + _key(query);
    final remembered = _memory[key];
    if (remembered != null) return remembered;

    final cached = await _readCache(key);
    if (cached != null) {
      _memory[key] = cached;
      return cached;
    }

    final point = await _queued(query);
    if (point == null) return null;

    _memory[key] = point;
    await _writeCache(key, point);
    return point;
  }

  /// Forgets every cached address, so a wrong pin can be looked up again.
  Future<void> clearCache() async {
    _memory.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().where(
        (key) => key.startsWith(_cachePrefix),
      )) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Without preferences the in-memory cache is already gone.
    }
  }

  Future<LatLng?> _queued(String query) {
    final next = _chain.then((_) => _request(query));
    // Failures must not break the queue for the next address.
    _chain = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<LatLng?> _request(String query) async {
    final waited = DateTime.now().difference(_lastCall);
    if (waited < _minGap) {
      await Future<void>.delayed(_minGap - waited);
    }
    _lastCall = DateTime.now();

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'format': 'jsonv2',
      'limit': '1',
      'countrycodes': 'ph',
      'q': query,
    });

    try {
      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': _userAgent,
            },
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) return null;
      final first = decoded.first;
      if (first is! Map) return null;

      final latitude = double.tryParse('${first['lat']}');
      final longitude = double.tryParse('${first['lon']}');
      if (latitude == null || longitude == null) return null;
      if (latitude.abs() > 90 || longitude.abs() > 180) return null;

      return LatLng(latitude, longitude);
    } catch (_) {
      // Offline, rate limited or unreadable: the caller shows the error.
      return null;
    }
  }

  Future<LatLng?> _readCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final parts = raw.split(',');
      if (parts.length != 2) return null;
      final latitude = double.tryParse(parts[0]);
      final longitude = double.tryParse(parts[1]);
      if (latitude == null || longitude == null) return null;
      return LatLng(latitude, longitude);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(String key, LatLng point) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, '${point.latitude},${point.longitude}');
    } catch (_) {
      // Caching is best effort.
    }
  }

  /// A stable, preference-safe key for an address.
  static String _key(String address) =>
      address.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}
