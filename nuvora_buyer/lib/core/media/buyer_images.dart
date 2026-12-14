// ============================================================
// buyer_images.dart
// Builds the same absolute image URLs the buyer website uses.
//
// The catalogue endpoints send the `image` field as an absolute
// URL built with Laravel's asset(), exactly like the website's
// cards. That URL keeps whatever host answered the request, so a
// cached payload can still carry `localhost` / `127.0.0.1`, and
// an older payload can carry a relative `storage/...` path.
// Image.network cannot load either on a phone.
//
// This helper normalises both cases against the API origin the
// app is actually talking to, without changing the backend, the
// stored paths or the field name the website uses.
// ============================================================

import 'dart:convert';

import '../api/buyer_api.dart';

class BuyerImages {
  BuyerImages._();

  /// The site origin behind the API base the app is actually talking to,
  /// e.g. `http://10.0.2.2:8000/api` -> `http://10.0.2.2:8000`.
  ///
  /// The resolved base is used once the app has probed its candidates, so a
  /// photo saved with an old host still points at the server that answered.
  static String? get origin {
    try {
      final uri = Uri.parse(BuyerApi.resolvedBaseUrl ?? BuyerApi.baseUrl);
      var path = uri.path;
      while (path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
      }
      if (path.endsWith('/api')) {
        path = path.substring(0, path.length - 4);
      }
      while (path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
      }
      return uri
          .replace(path: path, query: null, fragment: null)
          .toString()
          .replaceFirst(RegExp(r'/+$'), '');
    } catch (_) {
      // Release build without a server URL: no origin to build from.
      return null;
    }
  }

  /// Absolute, loadable URL for a value from the API, or null when
  /// there is nothing usable (the caller then shows a placeholder).
  static String? resolve(Object? raw) {
    var value = (raw ?? '').toString().trim();
    if (value.isEmpty) return null;

    // A filename with spaces (or another raw character a saved URL forgot to
    // encode) cannot be parsed or requested as-is.
    value = value.replaceAll(' ', '%20');

    // Protocol-relative URL.
    if (value.startsWith('//')) {
      final scheme = _originUri?.scheme ?? 'http';
      value = '$scheme:$value';
    }

    // A path, not a URL: storage/products/x.jpg, /storage/..., images/...
    final looksAbsolute = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(value);
    if (!looksAbsolute) return _join(value);

    Uri uri;
    try {
      uri = Uri.parse(value);
    } catch (_) {
      return _join(value);
    }
    if (!uri.hasScheme || uri.host.isEmpty) return _join(value);

    // A payload saved while the site answered on localhost, the emulator
    // alias, or an old private LAN address cannot be reached from the phone.
    // Re-point it at the API host the app is actually using, the same server
    // that serves the `image` field on Home and the website's cards.
    final appOrigin = _originUri;
    if (appOrigin != null &&
        _isPrivateHost(uri.host) &&
        appOrigin.host != uri.host) {
      return uri
          .replace(
            scheme: appOrigin.scheme,
            host: appOrigin.host,
            port: appOrigin.hasPort ? appOrigin.port : null,
          )
          .toString();
    }

    return uri.toString();
  }

  /// The website's field first (`image`, built by asset()), then the other
  /// names product payloads use. Null means "no photo".
  static String? forProduct(Map<String, dynamic> product) {
    for (final key in const [
      'image',
      'image_url',
      'thumbnail',
      'thumbnail_url',
      'thumb_url',
      'photo',
    ]) {
      final url = resolve(product[key]);
      if (url != null) return url;
    }

    // A payload that only carries the gallery still has a cover photo.
    final gallery = galleryOf(product);
    return gallery.isEmpty ? null : gallery.first.url;
  }

  /// Every real photo of a product, in the order the API sends them, as
  /// loadable absolute URLs.
  ///
  /// Handles the shapes the API has used over time: a list of maps
  /// (`url` / `thumb_url` / `color`), a list of plain strings, a JSON string
  /// of either, and the older `photos` / `gallery` keys.
  static List<({String url, String thumbUrl, String color})> galleryOf(
    Map<String, dynamic> product,
  ) {
    final images = <({String url, String thumbUrl, String color})>[];

    for (final key in const ['images', 'photos', 'gallery']) {
      for (final row in _asList(product[key])) {
        String? url;
        var thumbUrl = '';
        var color = '';

        if (row is Map) {
          for (final field in const ['url', 'image_url', 'image', 'path']) {
            url = resolve(row[field]);
            if (url != null) break;
          }
          thumbUrl = resolve(row['thumb_url'] ?? row['thumbnail']) ?? '';
          color =
              (row['color'] ?? row['color_name'] ?? '').toString().trim();
        } else {
          url = resolve(row);
        }

        if (url == null || url.isEmpty) continue;
        if (images.any((image) => image.url == url)) continue;

        images.add((url: url, thumbUrl: thumbUrl, color: color));
      }

      if (images.isNotEmpty) break;
    }

    return images;
  }

  /// A JSON list, a real list, or nothing.
  static List<dynamic> _asList(Object? raw) {
    if (raw is List) return raw;
    if (raw is String) {
      final text = raw.trim();
      if (text.startsWith('[')) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is List) return decoded;
        } catch (_) {
          // Not JSON: no list to read.
        }
      }
    }
    return const [];
  }

  static Uri? get _originUri {
    final base = origin;
    if (base == null) return null;
    try {
      return Uri.parse(base);
    } catch (_) {
      return null;
    }
  }

  /// Localhost, the Android emulator alias, and private LAN ranges. Photos
  /// written to those hosts are still valid files; only the host is stale.
  static bool _isPrivateHost(String host) {
    final value = host.toLowerCase();
    if (value == 'localhost' || value == '0.0.0.0' || value == '10.0.2.2') {
      return true;
    }

    final parts = value.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      final parsed = int.tryParse(part);
      if (parsed == null || parsed < 0 || parsed > 255) return false;
      octets.add(parsed);
    }

    if (octets[0] == 10 || octets[0] == 127) return true;
    if (octets[0] == 192 && octets[1] == 168) return true;
    if (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) return true;
    return false;
  }

  static String? _join(String relative) {
    final base = origin;
    if (base == null) return null;

    final clean = relative.startsWith('/')
        ? relative.substring(1)
        : relative;
    final root = base.endsWith('/') ? base : '$base/';
    try {
      return Uri.parse(root).resolve(clean).toString();
    } catch (_) {
      return '$root$clean';
    }
  }
}
