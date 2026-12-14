import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Anything the rider can be told about: an unreachable server, a rejected
/// login or a validation error.
class RiderApiException implements Exception {
  const RiderApiException(
    this.message, [
    this.statusCode,
    this.retryable = false,
  ]);

  final String message;
  final int? statusCode;

  /// True when the request never reached a working server (a timeout or a
  /// closed connection), so probing the addresses again may fix it.
  final bool retryable;

  @override
  String toString() => message;
}

/// Talks to the Nuvora rider API.
///
/// Signing in returns a Bearer token tied to the rider's Station Hub; every
/// assignment, scan, proof, earning and notification below is read from that
/// same hub, so nothing in the app is sample data.
class RiderApi {
  RiderApi._();

  static final RiderApi instance = RiderApi._();

  /// `--dart-define=NUVORA_API_BASE_URL=http://192.168.1.9:8000/api`
  ///
  /// Pinning the URL is the reliable way to run on a real phone; the automatic
  /// guesses below only cover the usual development cases.
  static const String _configured = String.fromEnvironment(
    'NUVORA_API_BASE_URL',
    defaultValue: '',
  );

  static const Duration _probeTimeout = Duration(milliseconds: 2500);

  static const String _tokenKey = 'rider_token';
  static const String _profileKey = 'rider_profile';

  /// `10.0.2.2` is the Android emulator's alias for the host PC. A real phone
  /// needs the PC's Wi-Fi address instead. `php artisan serve` listens on 8000
  /// by default; 8001 is used when 8000 is already taken.
  static const List<String> _androidCandidates = [
    'http://10.0.2.2:8000/api',
    'http://10.0.2.2:8001/api',
    // A USB phone reaches the PC through `adb reverse tcp:8000 tcp:8000`,
    // which needs no firewall rule and survives a change of Wi-Fi address.
    'http://127.0.0.1:8000/api',
    'http://192.168.100.9:8000/api',
    'http://192.168.100.9:8001/api',
    'http://192.168.1.9:8000/api',
    'http://192.168.1.9:8001/api',
  ];

  static const List<String> _desktopCandidates = [
    'http://127.0.0.1:8000/api',
    'http://127.0.0.1:8001/api',
    'http://192.168.100.9:8000/api',
    'http://192.168.1.9:8000/api',
  ];

  static String? _resolved;

  /// True when the address in use is the pinned `NUVORA_API_BASE_URL`, not one
  /// of the development guesses below.
  static bool _usingPinned = false;

  /// The URL in use, for the register screen and error messages.
  static String get baseUrl {
    final resolved = _resolved;
    if (resolved != null) return resolved;
    if (_configured.isNotEmpty) return _normalise(_configured);
    final candidates = _candidates;
    return candidates.isEmpty ? '' : candidates.first;
  }

  static List<String> get _candidates {
    if (kReleaseMode) return const [];
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _androidCandidates;
    }
    return _desktopCandidates;
  }

  /// `http://192.168.1.4/api` (no port) would target port 80, where nothing is
  /// listening in development, so every request would hang until it times out.
  static String _normalise(String url) {
    final trimmed = url.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'http' ||
        !uri.hasAuthority ||
        uri.hasPort) {
      return trimmed;
    }
    return uri.replace(port: 8000).toString();
  }

  static Future<String> _base() async {
    final resolved = _resolved;
    if (resolved != null) return resolved;

    // A pinned URL is trusted by a release build. While developing it is
    // probed like any other address: a stale PC address or an older copy of
    // the site would otherwise answer "the route api/rider/login could not be
    // found" and the app would never reach the server that is actually
    // running.
    if (_configured.isNotEmpty) {
      final pinned = _normalise(_configured);
      if (kReleaseMode || await _reachable(pinned)) {
        _usingPinned = true;
        return _resolved = pinned;
      }
      debugPrint(
        'Nuvora API: $pinned does not answer the rider sign-in route; '
        'looking for the server that does.',
      );
    }

    final candidates = _candidates;
    if (candidates.isEmpty) {
      throw const RiderApiException(
        'This build needs a server URL. Rebuild with '
        '--dart-define=NUVORA_API_BASE_URL=https://your-nuvora-site/api',
      );
    }

    for (final candidate in candidates) {
      if (await _reachable(candidate)) {
        _usingPinned = false;
        return _resolved = candidate;
      }
    }

    throw RiderApiException(
      'Cannot reach the Nuvora rider server. Start it with '
      '`php artisan serve --host=0.0.0.0 --port=8000` in the nuvora project, '
      'then run the app with '
      '--dart-define=NUVORA_API_BASE_URL=http://<your PC IP>:8000/api. '
      'This device and the PC must be on the same Wi-Fi.\n'
      'Tried: ${[
        if (_configured.isNotEmpty) _normalise(_configured),
        ...candidates,
      ].join(', ')}',
      null,
      false,
    );
  }

  /// Forgets the remembered development address after a connection failure.
  ///
  /// Without this, one good probe would pin the app to that address for the
  /// rest of the session, so a changed PC address (or a dropped Wi-Fi route)
  /// would leave every request timing out until the app restarted.
  static void resetServer() {
    _resolved = null;
    _usingPinned = false;
  }

  static Future<bool> _reachable(String candidate) async {
    final uri = Uri.tryParse('$candidate/rider/login');
    if (uri == null) return false;
    try {
      // A GET on a POST-only route answers 405, which proves both that the
      // server is running and that this is the Nuvora rider API. Any other
      // answer (a 404 from another site on the same port, a router page) must
      // not be adopted: signing in there would fail with "the route could not
      // be found" instead of pointing at the real problem.
      final response = await http.get(uri).timeout(_probeTimeout);
      return response.statusCode == 405;
    } catch (_) {
      return false;
    }
  }

  /* ── Session ── */

  Future<String?> _token() async =>
      (await SharedPreferences.getInstance()).getString(_tokenKey);

  Future<bool> hasSession() async => (await _token()) != null;

  /// Restores the rider who was signed in when the app was closed.
  ///
  /// Returns the login-shaped payload (`{'rider': {...}}`), or null when no
  /// token is stored.
  Future<Map<String, dynamic>?> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if ((prefs.getString(_tokenKey) ?? '').isEmpty) return null;

      final raw = prefs.getString(_profileKey);
      if (raw == null || raw.isEmpty) return {'rider': <String, dynamic>{}};

      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return {'rider': Map<String, dynamic>.from(decoded)};
        }
      } catch (_) {
        // A profile saved by an older build is not worth failing over.
      }
      return {'rider': <String, dynamic>{}};
    } catch (_) {
      // No preferences plugin (e.g. in a widget test): start signed out.
      return null;
    }
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_profileKey);
  }

  Future<void> logout() async {
    try {
      await _post('rider/logout', const {});
    } catch (_) {
      // The token is discarded either way.
    }
    await clearSession();
  }

  /* ── Account ── */

  Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await _post('rider/login', {
      'email': email.trim(),
      'password': password,
      'device_name': 'Nuvora Rider mobile',
    }, authenticated: false);

    final token = data['token']?.toString() ?? '';
    if (token.isEmpty) {
      throw const RiderApiException(
        'The Nuvora server did not return a sign-in token. Please update the '
        'server and try again.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    final rider = data['rider'];
    await prefs.setString(
      _profileKey,
      jsonEncode(rider is Map ? Map<String, dynamic>.from(rider) : {}),
    );

    return data;
  }

  Future<void> sendEmailCode(String email) async {
    await _request('email/otp/send', {'email': email.trim()});
  }

  Future<void> verifyEmailCode(String email, String code) async {
    await _request('email/otp/verify', {
      'email': email.trim(),
      'code': code.trim(),
    });
  }

  Future<Map<String, dynamic>> register(Map<String, String> fields) =>
      _request('rider-applications', fields);

  /// The approved logistics companies a rider can apply into, each with the
  /// station hubs it runs — `[{id, name, stations: [...]}]`.
  Future<List<Map<String, dynamic>>> logistics() async {
    final data = await _get('rider/logistics', authenticated: false);
    final list = data['logistics'];
    if (list is! List) {
      throw const RiderApiException(
        'The server did not return a logistics company list.',
      );
    }
    return [
      for (final item in list)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /* ── Work from the rider's Station Hub ── */

  /// What the Parcels tab shows: seller pickups, final deliveries and
  /// linehaul transfers currently assigned to this rider.
  Future<Map<String, dynamic>> parcels() => _get('rider/parcels');

  Future<Map<String, dynamic>> earnings() => _get('rider/earnings');

  /// Declares the COD cash on hand as handed to the Station Hub. The hub still
  /// counts and confirms it, so the remittance stays pending until then.
  Future<Map<String, dynamic>> remitCash() => _post('rider/remit', const {});

  Future<Map<String, dynamic>> notifications() => _get('rider/notifications');

  /* ── Handover checklist ── */

  /// The rider's own checklist for one assigned parcel, as the server holds
  /// it. It never changes the parcel's status.
  Future<Map<String, dynamic>> handoverChecklist(String trackingNumber) => _get(
    'rider/handover-checklist?tracking_number='
    '${Uri.encodeQueryComponent(trackingNumber)}',
  );

  /// Ticks or clears one checklist item for this parcel.
  Future<Map<String, dynamic>> saveHandoverChecklist({
    required String trackingNumber,
    required String item,
    required bool checked,
  }) => _post('rider/handover-checklist', {
    'tracking_number': trackingNumber,
    'item': item,
    'checked': checked,
  });

  Future<void> markNotificationRead(int notificationId) =>
      _post('rider/notifications/$notificationId/read', const {});

  Future<void> markAllNotificationsRead() =>
      _post('rider/notifications/read-all', const {});

  /// Records the scan that moves a pickup or linehaul parcel one step forward.
  /// Parcels a station hub has already scanned in for this rider
  /// (`GET /api/rider/station-receipts`). The drop-off screen polls this so
  /// the rider sees the station's receiving scan as soon as it happens.
  Future<List<Map<String, dynamic>>> stationReceipts() async {
    final data = await _get('rider/station-receipts');
    final rows = data['receipts'];
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  Future<String> scan({
    required String trackingNumber,
    required String scanType,
    required String scanKey,
  }) async {
    final data = await _post('rider/scans', {
      'tracking_number': trackingNumber,
      'scan_type': scanType,
      'scan_key': scanKey,
    });
    return data['message']?.toString() ?? 'Scan saved.';
  }

  /// Hands a parcel to the buyer: photo, recipient and any COD cash.
  Future<String> submitProof({
    required int deliveryId,
    required String recipientName,
    required String photoPath,
    double? cashCollected,
  }) async {
    final url = '${await _base()}/rider/deliveries/$deliveryId/proof';

    Future<http.Response> send() async {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers.addAll(await _authHeaders(json: false));
      request.fields['recipient_name'] = recipientName.trim();
      if (cashCollected != null) {
        request.fields['cash_collected'] = cashCollected.toStringAsFixed(2);
      }
      request.files.add(await http.MultipartFile.fromPath('photo', photoPath));

      final streamed = await request.send().timeout(
        const Duration(seconds: 60),
      );
      return http.Response.fromStream(streamed);
    }

    final data = await _guard(url, send, timeout: const Duration(seconds: 60));
    return data['message']?.toString() ?? 'Parcel delivered.';
  }

  Future<String> reportFailure(int deliveryId, String reason) async {
    final data = await _post('rider/deliveries/$deliveryId/fail', {
      'reason': reason,
    });
    return data['message']?.toString() ?? 'Issue sent to your Station Hub.';
  }

  Future<String> rescheduleDelivery(int deliveryId) async {
    final data = await _post(
      'rider/deliveries/$deliveryId/reschedule',
      const {},
    );
    return data['message']?.toString() ?? 'Delivery rescheduled.';
  }

  /* ── Delivery flow additions ── */

  /// Package detail the Phase 1 pickup screen reads: SKU, dimensions and
  /// handling for every line, from the order the seller packed.
  Future<Map<String, dynamic>> parcelExtras(String trackingNumber) => _get(
    'rider/parcel-extras?tracking_number='
    '${Uri.encodeQueryComponent(trackingNumber)}',
  );

  /// Every parcel this rider already delivered, newest first.
  Future<Map<String, dynamic>> deliveredParcels() =>
      _get('rider/deliveries/delivered');

  /// Read-only summary (timeline, POD photo, signature) of one delivered
  /// parcel.
  Future<Map<String, dynamic>> deliveredSummary(int deliveryId) =>
      _get('rider/deliveries/$deliveryId/summary');

  /// One request for the whole Phase 4 handover: photo, signature, recipient,
  /// cash counted and the GPS fix. The server completes the delivery through
  /// the existing status flow and refuses a second send.
  Future<Map<String, dynamic>> submitHandover({
    required int deliveryId,
    required String recipientName,
    required String photoPath,
    required String signaturePath,
    double? cashReceived,
    double? latitude,
    double? longitude,
    DateTime? capturedAt,
  }) async {
    final url = '${await _base()}/rider/deliveries/$deliveryId/handover';

    Future<http.Response> send() async {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers.addAll(await _authHeaders(json: false));
      request.fields['recipient_name'] = recipientName.trim();
      if (cashReceived != null) {
        request.fields['cash_received'] = cashReceived.toStringAsFixed(2);
      }
      if (latitude != null) request.fields['gps_latitude'] = '$latitude';
      if (longitude != null) request.fields['gps_longitude'] = '$longitude';
      if (capturedAt != null) {
        request.fields['captured_at'] = capturedAt.toUtc().toIso8601String();
      }
      request.files.add(await http.MultipartFile.fromPath('photo', photoPath));
      request.files.add(
        await http.MultipartFile.fromPath('signature', signaturePath),
      );

      final streamed = await request.send().timeout(
        const Duration(seconds: 90),
      );
      return http.Response.fromStream(streamed);
    }

    return _guard(url, send, timeout: const Duration(seconds: 90));
  }

  /// Tells the seller their parcel was collected. Never changes a status, and
  /// a failure here never blocks the pickup the rider already made.
  Future<void> sellerPickupNotice(String trackingNumber) async {
    try {
      await _post('rider/seller-pickup-notice', {
        'tracking_number': trackingNumber,
      });
    } catch (_) {
      // The pickup itself already succeeded on the server.
    }
  }

  /* ── Address proxy for the application form ── */

  /// GET a JSON list from the API — used by the PSGC address proxy behind
  /// the province / city / barangay pickers.
  Future<List<Map<String, dynamic>>> getList(
    String path, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final url = '${await _base()}/$path';
    try {
      final response = await http
          .get(Uri.parse(url), headers: const {'Accept': 'application/json'})
          .timeout(timeout);
      final status = response.statusCode;
      final decoded = jsonDecode(response.body);

      if (status >= 400) {
        final message = decoded is Map ? decoded['error']?.toString() : null;
        throw RiderApiException(
          message ?? 'Could not load $url (HTTP $status).',
          status,
        );
      }
      if (decoded is! List) {
        throw RiderApiException('Unexpected response from $url.');
      }

      return [
        for (final item in decoded)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } on TimeoutException {
      resetServer();
      throw RiderApiException(
        'No answer from $url after ${timeout.inSeconds}s.',
        null,
        true,
      );
    } on http.ClientException catch (error) {
      debugPrint('Nuvora API: $error ($url)');
      resetServer();
      throw const RiderApiException(
        'Cannot reach the Nuvora server. Check that it is running with '
        '--host=0.0.0.0 and that this device is on the same Wi-Fi.',
        null,
        true,
      );
    } on FormatException {
      throw RiderApiException('Could not read the Nuvora response from $url.');
    }
  }

  /* ── Requests ── */

  Future<Map<String, dynamic>> _get(
    String path, {
    bool authenticated = true,
  }) async {
    Future<Map<String, dynamic>> attempt() async {
      final url = '${await _base()}/$path';
      return _guard(
        url,
        () async => http.get(
          Uri.parse(url),
          headers: authenticated ? await _authHeaders(json: false) : _jsonHeaders,
        ),
      );
    }

    try {
      return await attempt();
    } on RiderApiException catch (error) {
      // Probe the addresses again and retry once: the cached one may be stale,
      // or it may answer but not hold the Nuvora rider routes at all.
      if (_usingPinned) rethrow;
      if (!error.retryable && error.statusCode != 404) rethrow;
      resetServer();
      return attempt();
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
  }) async {
    Future<Map<String, dynamic>> attempt() async {
      final url = '${await _base()}/$path';
      return _guard(
        url,
        () async => http.post(
          Uri.parse(url),
          headers: authenticated ? await _authHeaders() : _jsonHeaders,
          body: jsonEncode(body),
        ),
      );
    }

    try {
      return await attempt();
    } on RiderApiException catch (error) {
      // Sign-in and the other unauthenticated calls are safe to retry; a
      // signed-in POST (a scan, a cash hand-in) is not, so only report it.
      final missingRoute = error.statusCode == 404;
      if (!error.retryable && !missingRoute) rethrow;
      if (!authenticated) {
        resetServer();
        return attempt();
      }
      rethrow;
    }
  }

  /// Application intake and OTP calls, which need no token.
  Future<Map<String, dynamic>> _request(
    String path,
    Map<String, String> fields, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final url = '${await _base()}/$path';
    try {
      final response = await http
          .post(Uri.parse(url), headers: _jsonHeaders, body: jsonEncode(fields))
          .timeout(timeout);
      return _body(response, url);
    } on TimeoutException {
      resetServer();
      throw RiderApiException(
        'No answer from $url after ${timeout.inSeconds}s. Is '
        '`php artisan serve --host=0.0.0.0` still running?',
        null,
        true,
      );
    } on http.ClientException catch (error) {
      debugPrint('Nuvora API: $error ($url)');
      resetServer();
      throw RiderApiException(
        'Cannot reach $url. Check the server is running with --host=0.0.0.0, '
        'that this phone and the PC share the same Wi-Fi, and that Windows '
        'Firewall allows port ${Uri.parse(url).port}.',
        null,
        true,
      );
    }
  }

  Future<Map<String, dynamic>> _guard(
    String url,
    Future<http.Response> Function() send, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    try {
      final response = await send().timeout(timeout);
      return _body(response, url);
    } on TimeoutException {
      resetServer();
      throw RiderApiException(
        'No answer from $url after ${timeout.inSeconds}s. Is '
        '`php artisan serve --host=0.0.0.0` still running?',
        null,
        true,
      );
    } on http.ClientException catch (error) {
      debugPrint('Nuvora API: $error ($url)');
      resetServer();
      throw RiderApiException(
        'Cannot reach $url. Check the server is running with --host=0.0.0.0, '
        'that this phone and the PC share the same Wi-Fi, and that Windows '
        'Firewall allows port ${Uri.parse(url).port}.',
        null,
        true,
      );
    }
  }

  static const Map<String, String> _jsonHeaders = {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  Future<Map<String, String>> _authHeaders({bool json = true}) async {
    final token = await _token();
    if (token == null || token.isEmpty) {
      throw const RiderApiException('Please sign in again.', 401);
    }
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Map<String, dynamic> _body(http.Response response, String url) {
    Map<String, dynamic> data;
    try {
      data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (_) {
      throw RiderApiException(
        'Could not read the Nuvora response from $url '
        '(HTTP ${response.statusCode}).',
        response.statusCode,
      );
    }

    if (response.statusCode >= 400) {
      final errors = data['errors'];
      var message = data['message']?.toString();
      if (errors is Map && errors.isNotEmpty) {
        final firstError = errors.values.first;
        if (firstError is List && firstError.isNotEmpty) {
          message = firstError.first.toString();
        }
      }
      final text = message ?? 'Request failed. Please try again.';
      // Name the server when the route is missing, so a wrong address (an
      // older copy of the site, a different app on the same host) is obvious
      // instead of looking like a broken sign-in.
      throw RiderApiException(
        response.statusCode == 404 ? '$text ($url)' : text,
        response.statusCode,
      );
    }

    return data;
  }
}
