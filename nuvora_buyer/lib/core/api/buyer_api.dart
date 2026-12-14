import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/buyer_guest_cart.dart';
import '../data/buyer_guest_wishlist.dart';
import '../data/buyer_recent_searches.dart';

/// One file picked on the phone, ready to upload with a form request.
class BuyerUpload {
  const BuyerUpload({required this.bytes, required this.name});

  final List<int> bytes;
  final String name;
}

/// Anything the buyer can be told about: an unreachable server, a rejected
/// login, a failed OTP or a validation error.
class BuyerApiException implements Exception {
  const BuyerApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Talks to the Nuvora buyer API.
///
/// Registration and login mirror the rider app: an email OTP gates account
/// creation, signing in returns a Bearer token, and every later request is
/// made with that token instead of a session cookie.
class BuyerApi {
  BuyerApi._();

  static final BuyerApi instance = BuyerApi._();

  /// `--dart-define=NUVORA_API_BASE_URL=http://192.168.1.4:8000/api`
  ///
  /// Pinning the URL is the reliable way to run on a real phone. Without it,
  /// debug builds fall back to the usual development hosts.
  static const String _configured = String.fromEnvironment(
    'NUVORA_API_BASE_URL',
    defaultValue: '',
  );

  /// Where the app looks for the Laravel server when no URL was pinned with
  /// `--dart-define`. `10.0.2.2` is the Android emulator's alias for the host
  /// PC; a real phone needs the PC's Wi-Fi address, or `127.0.0.1` after
  /// `adb reverse tcp:8000 tcp:8000`. Every candidate is probed at once, so
  /// the first reachable one wins and the phone does not wait on dead hosts.
  static const List<String> _androidCandidates = [
    'http://10.0.2.2:8000/api',
    'http://10.0.2.2:8001/api',
    'http://192.168.100.9:8000/api',
    'http://192.168.100.9:8001/api',
    'http://127.0.0.1:8000/api',
  ];

  static const List<String> _desktopCandidates = [
    'http://127.0.0.1:8000/api',
    'http://127.0.0.1:8001/api',
    'http://192.168.100.9:8000/api',
  ];

  static const Duration _probeTimeout = Duration(milliseconds: 1500);

  static String? _resolved;
  static Future<String>? _resolving;

  static const String _tokenKey = 'buyer_token';
  static const String _profileKey = 'buyer_profile';

  /// `10.0.2.2` is the Android emulator's alias for the host PC. A real phone
  /// needs the PC's Wi-Fi address instead. `php artisan serve` listens on 8000
  /// by default.
  static String get baseUrl {
    if (_configured.isNotEmpty) {
      return _configured.trim().replaceFirst(RegExp(r'/+$'), '');
    }

    if (kReleaseMode) {
      throw const BuyerApiException(
        'This build needs a server URL. Rebuild with '
        '--dart-define=NUVORA_API_BASE_URL=https://your-nuvora-site/api',
      );
    }

    final resolved = _resolved;
    if (resolved != null) return resolved;

    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    return 'http://$host:8000/api';
  }

  /// The API base this run is really using, or null before it is known.
  ///
  /// [baseUrl] is the configured/fallback value; this getter reports the
  /// candidate that actually answered, so shared helpers (image URLs) point
  /// at the same server the requests go to.
  static String? get resolvedBaseUrl {
    if (_configured.isNotEmpty) return baseUrl;
    return _resolved;
  }

  static List<String> get _candidates {
    if (kReleaseMode) return const [];
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _androidCandidates;
    }
    return _desktopCandidates;
  }

  /// The first candidate that answers, resolved once per app run.
  static Future<String> _base() {
    if (_configured.isNotEmpty) return Future.value(baseUrl);

    final resolved = _resolved;
    if (resolved != null) return Future.value(resolved);

    final pending = _resolving;
    if (pending != null) return pending;

    final future = _resolve().then<String>(
      (url) {
        _resolved = url;
        return url;
      },
      onError: (Object error, StackTrace stackTrace) {
        // Never memoise a failed lookup: the next pull-to-refresh retries.
        _resolving = null;
        throw error;
      },
    );

    _resolving = future;
    return future;
  }

  static Future<String> _resolve() async {
    final candidates = _candidates;
    if (candidates.isEmpty) {
      throw const BuyerApiException(
        'This build needs a server URL. Rebuild with '
        '--dart-define=NUVORA_API_BASE_URL=https://your-nuvora-site/api',
      );
    }

    final completer = Completer<String>();
    var pending = candidates.length;

    for (final candidate in candidates) {
      _reachable(candidate).then((ok) {
        if (ok && !completer.isCompleted) completer.complete(candidate);
      }).whenComplete(() {
        pending--;
        if (pending == 0 && !completer.isCompleted) {
          completer.completeError(
            const BuyerApiException(
              'Cannot reach the Nuvora server. Start it with '
              '`php artisan serve --host=0.0.0.0 --port=8000`, then check that '
              'this phone and the PC are on the same Wi-Fi (or run '
              '`adb reverse tcp:8000 tcp:8000` and keep the phone on USB).',
            ),
          );
        }
      });
    }

    return completer.future;
  }

  /// A cheap public read: any HTTP answer proves the server is reachable.
  static Future<bool> _reachable(String candidate) async {
    final uri = Uri.tryParse('$candidate/landing/featured?limit=1');
    if (uri == null) return false;
    try {
      await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_probeTimeout);
      return true;
    } catch (_) {
      return false;
    }
  }

  /* ── Session ── */

  Future<String?> _token() async =>
      (await SharedPreferences.getInstance()).getString(_tokenKey);

  Future<bool> hasSession() async => (await _token()) != null;

  /// Restores the buyer who was signed in when the app was closed.
  ///
  /// Returns the login-shaped payload (`{'buyer': {...}}`), or null when no
  /// token is stored.
  Future<Map<String, dynamic>?> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if ((prefs.getString(_tokenKey) ?? '').isEmpty) return null;

      final raw = prefs.getString(_profileKey);
      if (raw == null || raw.isEmpty) return {'buyer': <String, dynamic>{}};

      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return {'buyer': Map<String, dynamic>.from(decoded)};
        }
      } catch (_) {
        // A profile saved by an older build is not worth failing over.
      }
      return {'buyer': <String, dynamic>{}};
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
      await _post('buyer/logout', const {});
    } catch (_) {
      // The token is discarded either way.
    }
    await clearSession();
  }

  /// Ends the session locally even when the server cannot be reached, and
  /// removes every piece of buyer data kept on this device (token, cached
  /// profile, guest cart, guest wishlist and recent searches).
  Future<void> clearLocalSession() async {
    try {
      await _post('buyer/logout', const {});
    } catch (_) {
      // Continue: the phone is cleared either way.
    }

    await clearSession();

    try {
      await BuyerGuestCart.clear();
      await BuyerGuestWishlist.clear();
      await BuyerRecentSearches.clear();
    } catch (_) {
      // A missing preferences plugin must not block the sign-out.
    }
  }

  /* ── Account ── */

  Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await _post(
      'buyer/login',
      {
        'email': email.trim(),
        'password': password,
        'device_name': 'Nuvora Buyer mobile',
      },
      authenticated: false,
    );

    final token = data['token']?.toString() ?? '';
    if (token.isEmpty) {
      throw const BuyerApiException(
        'The Nuvora server did not return a sign-in token. Please update the '
        'server and try again.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    final buyer = data['buyer'];
    await prefs.setString(
      _profileKey,
      jsonEncode(buyer is Map ? Map<String, dynamic>.from(buyer) : {}),
    );

    // The website merges a guest cart into the account cart on sign-in; the
    // app does the same through the same backend merge (no duplicates).
    await _mergeGuestCart();

    // Same for anything hearted while signed out.
    await _mergeGuestWishlist();

    return data;
  }

  /// Pushes anything added while signed out into the real account cart.
  ///
  /// The backend matches product + variant, so an item the buyer already has
  /// has its quantity increased instead of being duplicated. A failed merge
  /// keeps the guest cart on the device for the next sign-in.
  Future<void> _mergeGuestCart() async {
    try {
      final lines = await BuyerGuestCart.items();
      if (lines.isEmpty) return;

      await _post('buyer/cart/sync', {'items': lines});
      await BuyerGuestCart.clear();
    } catch (_) {
      // Keep the guest cart; the account cart is still correct.
    }
  }

  /// Pushes the products hearted while signed out into the account
  /// wishlist (`wishlists`, the same rows the website's /wishlist shows).
  ///
  /// The backend skips products already saved, so an item is never
  /// duplicated. A failed merge keeps the guest list for the next sign-in.
  Future<void> _mergeGuestWishlist() async {
    try {
      final ids = await BuyerGuestWishlist.items();
      if (ids.isEmpty) return;

      await _post('buyer/wishlist/sync', {'product_ids': ids});
      await BuyerGuestWishlist.clear();
    } catch (_) {
      // Keep the guest wishlist; the account wishlist is still correct.
    }
  }

  /// The signed-in buyer as the server currently sees them.
  Future<Map<String, dynamic>> me() => _get('buyer/me');

  Future<void> sendEmailCode(String email) async {
    await _request('email/otp/send', {'email': email.trim()});
  }

  Future<void> verifyEmailCode(String email, String code) async {
    await _request('email/otp/verify', {
      'email': email.trim(),
      'code': code.trim(),
    });
  }

  /// `buyer/register` only succeeds once the code was verified, so call
  /// [verifyEmailCode] first.
  Future<Map<String, dynamic>> register(Map<String, String> fields) =>
      _request('buyer/register', fields);

  /* ── Home catalogue ── */

  /// Featured Products, from the same public endpoint the buyer website uses.
  /// The endpoint accepts at most 12 cards per request.
  Future<List<Map<String, dynamic>>> featuredProducts({int limit = 12}) =>
      _catalogProducts('landing/featured', limit > 12 ? 12 : limit);

  /// The newest products. These used to be the "New Arrivals" row and now
  /// live under Featured Products. The endpoint accepts at most 8 cards.
  Future<List<Map<String, dynamic>>> newArrivals({int limit = 8}) =>
      _catalogProducts('landing/new-arrivals', limit > 8 ? 8 : limit);

  Future<List<Map<String, dynamic>>> bestSellers({int limit = 12}) =>
      _catalogProducts('landing/best-sellers', limit > 12 ? 12 : limit);

  /// Featured products personalized from this buyer's own searches
  /// (`GET /api/buyer/personalized-featured`). The server fills the row with
  /// popular/newest products when the history is empty, so it is never empty.
  Future<List<Map<String, dynamic>>> personalizedFeatured({int limit = 8}) async {
    if (!await hasSession()) return const [];

    final data = await _get(
      'buyer/personalized-featured?limit=${limit.clamp(1, 12)}',
    );
    return _mapList(data['products']);
  }

  /// Records one cleaned keyword in the signed-in buyer's own history
  /// (`POST /api/buyer/search-history`). Guests keep their terms on the phone.
  Future<void> recordSearch(String keyword) async {
    if (!await hasSession()) return;
    await _post('buyer/search-history', {'keyword': keyword});
  }

  /// Clears only this buyer's history (`DELETE /api/buyer/search-history`),
  /// so the Featured row falls back to the popular/newest products.
  Future<void> clearSearchHistory() async {
    if (!await hasSession()) return;
    await _delete('buyer/search-history');
  }

  Future<List<Map<String, dynamic>>> hotProducts({int limit = 12}) =>
      _catalogProducts('landing/hot-products', limit > 12 ? 12 : limit);

  Future<List<Map<String, dynamic>>> topProducts({int limit = 12}) =>
      _catalogProducts('landing/top-products', limit > 12 ? 12 : limit);

  /// Cart, wishlist and notification counts for the signed-in buyer.
  Future<Map<String, dynamic>> summary() => _get('buyer/summary');

  /// The buyer's real cart, exactly as the website's cart page reads it.
  ///
  /// Each item carries the live product name, image, price, stock and
  /// availability, plus `price_changed` / `unavailable_reason` warnings.
  Future<Map<String, dynamic>> cart() => _get('buyer/cart');

  /// Changes one cart line's quantity. The server clamps it to stock and
  /// answers with `capped: true` when it had to.
  Future<Map<String, dynamic>> updateCartItem(int cartItemId, int qty) =>
      _patch('buyer/cart/$cartItemId', {'qty': qty.clamp(1, 99)});

  /// Removes one cart line from the account cart.
  Future<Map<String, dynamic>> removeCartItem(int cartItemId) =>
      _delete('buyer/cart/$cartItemId');

  /// Merges a guest cart into the account cart (same merge the website uses).
  Future<Map<String, dynamic>> syncCart(List<Map<String, dynamic>> items) =>
      _post('buyer/cart/sync', {'items': items});

  /// The website's checkout data: cart lines, saved addresses, delivery
  /// options and the server-computed merchandise total.
  Future<Map<String, dynamic>> checkout() => _get('buyer/checkout');

  /// Places the order through the website's own checkout rules (stock,
  /// voucher, shipping fee, notifications) and returns the order number.
  Future<Map<String, dynamic>> placeOrder(Map<String, dynamic> payload) =>
      _post('buyer/orders', payload);

  /// The signed-in buyer's real account, saved addresses and counts.
  Future<Map<String, dynamic>> profile() => _get('buyer/profile');

  /// Saves the same personal fields the website's profile form saves. The
  /// response is the website's own validation, so an invalid birthday or a
  /// taken username fails here exactly as it does on the web.
  Future<Map<String, dynamic>> updateProfile(
    Map<String, dynamic> fields, {
    List<int>? photoBytes,
    String photoName = 'profile_photo.jpg',
  }) async {
    if (photoBytes == null) return _post('buyer/profile', fields);

    // The website's profile form is multipart because of the photo upload;
    // sending the same fields here keeps one backend for both surfaces.
    final url = '${await _base()}/buyer/profile';
    final request = http.MultipartRequest('POST', Uri.parse(url))
      ..headers.addAll(await _authHeaders(json: false));

    fields.forEach((key, value) {
      if (value != null) request.fields[key] = value.toString();
    });

    request.files.add(
      http.MultipartFile.fromBytes(
        'profile_photo',
        photoBytes,
        filename: photoName,
      ),
    );

    return _guard(url, () async {
      final streamed = await request.send();
      return http.Response.fromStream(streamed);
    });
  }

  /// The website's password change, reached with the app token.
  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) =>
      _post('buyer/profile/password', {
        'current_password': currentPassword,
        'new_password': newPassword,
        'new_password_confirmation': confirmPassword,
      });

  /// The buyer's own orders, shaped for the app's order tabs.
  Future<Map<String, dynamic>> orders() => _get('buyer/orders');

  /// One order with its real items, totals, timeline and per-item review and
  /// return state — the same rows the website's order page uses.
  Future<Map<String, dynamic>> orderDetail(int orderId) =>
      _get('buyer/orders/$orderId');

  /// The buyer-visible order timeline from the same controller and status
  /// history the website's `orders/{id}/timeline` endpoint reads.
  Future<Map<String, dynamic>> orderTimeline(int orderId) =>
      _get('buyer/orders/$orderId/timeline');

  /// Cancels an order that has not shipped yet. The reason is stored on the
  /// cancellation history row and pushed to the seller's notification and
  /// order details, so the store can see why the order was cancelled.
  ///
  /// The backend rejects the request once the order is shipped (HTTP 422).
  Future<Map<String, dynamic>> cancelOrder(
    int orderId, {
    required String reason,
    String remarks = '',
  }) =>
      _post('buyer/orders/$orderId/cancel', {
        'reason': reason,
        if (remarks.trim().isNotEmpty) 'remarks': remarks.trim(),
      });

  /* ── Reviews ── */

  /// The buyer's own reviews, newest first, for the Reviewed tab.
  Future<Map<String, dynamic>> myReviews() => _get('buyer/reviews');

  Future<Map<String, dynamic>> submitReview({
    required int orderId,
    required int itemId,
    required int rating,
    String body = '',
    bool maskName = true,
    List<BuyerUpload> photos = const [],
  }) =>
      _multipart(
        'buyer/orders/$orderId/items/$itemId/review',
        {
          'rating': rating,
          'body': body,
          'mask_name': maskName ? 1 : 0,
        },
        files: photos,
      );

  Future<Map<String, dynamic>> updateReview({
    required int reviewId,
    required int rating,
    String body = '',
    bool maskName = true,
    List<BuyerUpload> photos = const [],
  }) =>
      _multipart(
        'buyer/reviews/$reviewId',
        {
          'rating': rating,
          'body': body,
          'mask_name': maskName ? 1 : 0,
        },
        files: photos,
        method: 'PUT',
      );

  /* ── Returns and refunds ── */

  Future<Map<String, dynamic>> returnContext(int orderId, int itemId) =>
      _get('buyer/orders/$orderId/items/$itemId/return');

  Future<Map<String, dynamic>> returnQuote({
    required int orderId,
    required int itemId,
    required int quantity,
    required String reason,
  }) =>
      _post('buyer/orders/$orderId/items/$itemId/return/quote', {
        'quantity': quantity,
        'reason': reason,
      });

  Future<Map<String, dynamic>> submitReturn({
    required int orderId,
    required int itemId,
    required int quantity,
    required String type,
    required String reason,
    required String details,
    List<BuyerUpload> photos = const [],
    String? refundMethod,
    String? bankName,
    String? accountName,
    String? accountNumber,
  }) =>
      _multipart(
        'buyer/orders/$orderId/items/$itemId/return',
        {
          'quantity': quantity,
          'type': type,
          'reason': reason,
          'details': details,
          if (refundMethod != null) 'refund_method': refundMethod,
          if (bankName != null && bankName.trim().isNotEmpty)
            'bank_name': bankName.trim(),
          if (accountName != null) 'account_name': accountName.trim(),
          if (accountNumber != null) 'account_number': accountNumber.trim(),
        },
        files: photos,
      );

  Future<Map<String, dynamic>> returns() => _get('buyer/returns');

  Future<Map<String, dynamic>> returnDetail(int returnId) =>
      _get('buyer/returns/$returnId');

  Future<Map<String, dynamic>> returnAction(
    int returnId,
    String action, {
    Map<String, dynamic> body = const {},
  }) =>
      _post('buyer/returns/$returnId/$action', body);

  /// The buyer's claimed vouchers for the stores in this order, with the
  /// server's eligibility reason and discount (read-only preview).
  Future<Map<String, dynamic>> checkoutVouchers(
    List<Map<String, dynamic>> items, {
    double shippingFee = 50,
  }) =>
      _post('buyer/checkout/vouchers', {
        'items': [
          for (final item in items)
            {
              'id': (item['product_id'] as num?)?.toInt() ?? 0,
              'price': (item['price'] as num?)?.toDouble() ?? 0,
              'qty': (item['qty'] as num?)?.toInt() ?? 1,
            },
        ],
        'shipping_fee': shippingFee,
      });

  /// Saved delivery addresses (`GET /api/buyer/addresses`).
  Future<List<Map<String, dynamic>>> addresses() async {
    final data = await _get('buyer/addresses');
    final rows = data['addresses'];
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// Saves a delivery address with the website's own validation, including
  /// the 10-address limit and the PH mobile format.
  Future<Map<String, dynamic>> createAddress(Map<String, dynamic> fields) =>
      _post('buyer/addresses', fields);

  Future<Map<String, dynamic>> updateAddress(
    int addressId,
    Map<String, dynamic> fields,
  ) =>
      _put('buyer/addresses/$addressId', fields);

  Future<Map<String, dynamic>> deleteAddress(int addressId) =>
      _delete('buyer/addresses/$addressId');

  Future<Map<String, dynamic>> setDefaultAddress(int addressId) =>
      _patch('buyer/addresses/$addressId/default', const {});

  /// Previews a voucher code against the selected cart lines, using the same
  /// validation the website's cart page uses.
  Future<Map<String, dynamic>> validateVoucher(
    String code,
    List<Map<String, dynamic>> items,
  ) =>
      _post('buyer/vouchers/validate', {
        'code': code.trim().toUpperCase(),
        'items': items,
      });

  /// Adds a product to the account cart (same cart table as the website).
  ///
  /// A signed-out buyer's item goes into the device guest cart and is merged
  /// into the account cart on the next sign-in, exactly like the website.
  Future<Map<String, dynamic>> addToCart(
    int productId, {
    int? variantId,
    int qty = 1,
  }) async {
    if (!await hasSession()) {
      final count = await BuyerGuestCart.add(
        productId,
        variantId: variantId,
        qty: qty,
      );

      return {
        'success': true,
        'guest': true,
        'cart_count': count,
        'message': 'Saved in your cart. Sign in to check out.',
      };
    }

    return _post('buyer/cart', {
      'product_id': productId,
      if (variantId != null) 'variant_id': variantId,
      'qty': qty.clamp(1, 99),
    });
  }

  /// Server-side search used by the search bar: the exact products and
  /// stores the website's `/search` page shows, in the app's card shape.
  Future<Map<String, dynamic>> search(String query) async {
    final term = query.trim();
    if (term.length < 2) {
      return {
        'products': <Map<String, dynamic>>[],
        'stores': <Map<String, dynamic>>[],
      };
    }

    final data = await _publicGet(
      'buyer/search?q=${Uri.encodeQueryComponent(term)}',
    );

    return {
      'products': _mapList(data['products']),
      'stores': _mapList(data['stores']),
    };
  }

  /// Search by photo.
  ///
  /// The labels ML Kit read on the phone are matched against the same approved
  /// products as the text search. Only the labels travel; the photo never
  /// leaves the device.
  Future<Map<String, dynamic>> searchByPhotoLabels(List<String> labels) async {
    final clean = labels
        .map((label) => label.trim().toLowerCase())
        .where((label) => label.length >= 3)
        .toSet()
        .take(8)
        .toList();

    if (clean.isEmpty) {
      return {
        'keywords': <String>[],
        'products': <Map<String, dynamic>>[],
      };
    }

    final data = await _publicGet(
      'buyer/search/photo?labels=${Uri.encodeQueryComponent(clean.join(','))}',
    );

    final keywords = data['keywords'];

    return {
      'keywords': keywords is List
          ? [
              for (final keyword in keywords)
                if (keyword != null) keyword.toString(),
            ]
          : clean,
      'products': _mapList(data['products']),
    };
  }

  /// Product-only search, kept for callers that do not need store results.
  Future<List<Map<String, dynamic>>> searchProducts(String query) async {
    final data = await search(query);
    return (data['products'] as List).cast<Map<String, dynamic>>();
  }

  List<Map<String, dynamic>> _mapList(Object? rows) => [
        if (rows is List)
          for (final row in rows)
            if (row is Map) Map<String, dynamic>.from(row),
      ];

  /* ── Product detail & store pages ── */

  /// The same product the website's `/products/{id}` page renders: every
  /// photo, the variant matrix, description, specs, rating and store card.
  /// Throws a 404 [BuyerApiException] when the product is no longer available.
  Future<Map<String, dynamic>> productDetail(int productId) =>
      _publicGet('products/$productId');

  /// Store header + stats: the same numbers the website store page shows
  /// (`GET /stores/{id}/stats`).
  Future<Map<String, dynamic>> storeSummary(int sellerId) =>
      _publicGet('stores/$sellerId/stats');

  /// Logo, banner, tagline, about text and policies (`GET /stores/{id}/extra`).
  Future<Map<String, dynamic>> storeExtra(int sellerId) =>
      _publicGet('stores/$sellerId/extra');

  /// One page of the store's real products (`GET /stores/{id}/products`).
  Future<Map<String, dynamic>> storeProducts(
    int sellerId, {
    int page = 1,
    String sort = 'newest',
  }) =>
      _publicGet('stores/$sellerId/products?page=$page&sort=$sort');

  /// The store's live vouchers (`GET /api/stores/{id}/vouchers`).
  Future<List<Map<String, dynamic>>> storeVouchers(int sellerId) async {
    final data = await _publicGet('stores/$sellerId/vouchers');
    final rows = data['vouchers'];
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// The products on the signed-in buyer's wishlist.
  Future<List<Map<String, dynamic>>> wishlistItems() async {
    final data = await _get('buyer/wishlist');
    final rows = data['items'];
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// Adds or removes a product from the wishlist.
  ///
  /// Signed out, the heart is kept on the device and merged into the
  /// account wishlist on the next sign-in — exactly like the guest cart.
  /// Signed in, this writes the website's own `wishlists` row.
  Future<Map<String, dynamic>> toggleWishlist(int productId) async {
    if (!await hasSession()) {
      final saved = await BuyerGuestWishlist.toggle(productId);

      return {
        'success': true,
        'guest': true,
        'wishlisted': saved,
        'wishlist_count': await BuyerGuestWishlist.count(),
      };
    }

    return _post('buyer/wishlist/toggle', {'product_id': productId});
  }

  /// Removes a product from the wishlist without toggling it back on.
  /// Signed in, this deletes the same row the website's wishlist deletes.
  Future<Map<String, dynamic>> removeWishlistItem(
    int productId, {
    String? slug,
  }) async {
    if (!await hasSession()) {
      await BuyerGuestWishlist.remove(productId);

      return {
        'success': true,
        'guest': true,
        'wishlisted': false,
        'wishlist_count': await BuyerGuestWishlist.count(),
      };
    }

    final query = (slug ?? '').isEmpty
        ? ''
        : '?slug=${Uri.encodeQueryComponent(slug!)}';

    return _delete('buyer/wishlist/$productId$query');
  }

  /// Merges the device wishlist into the account wishlist (same call the
  /// website's sign-in merge uses).
  Future<Map<String, dynamic>> syncWishlist(List<int> productIds) =>
      _post('buyer/wishlist/sync', {'product_ids': productIds});

  /// The same `wishlists` rows as [wishlistItems], plus the live stock, store
  /// and availability the Wishlist screen shows. The stored name, price and
  /// photo stay exactly as the website saved them.
  Future<List<Map<String, dynamic>>> liveWishlistItems() async {
    final data = await _get('buyer/wishlist/items');
    final rows = data['items'];
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// One page of the buyer's notifications — the same `notifications` rows,
  /// read state and tab counts as the website's notifications page.
  Future<Map<String, dynamic>> notifications({
    String tab = 'all',
    int page = 1,
    String search = '',
  }) {
    final params = <String, String>{
      'tab': tab,
      'page': '$page',
      if (search.trim().isNotEmpty) 'search': search.trim(),
    };
    final query = params.entries
        .map((entry) =>
            '${entry.key}=${Uri.encodeQueryComponent(entry.value)}')
        .join('&');

    return _get('buyer/notifications?$query');
  }

  /// Unread count from the same rows the website's bell badge counts.
  Future<int> unreadNotificationCount() async {
    final data = await _get('buyer/notifications/unread-count');
    return (data['count'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, dynamic>> markNotificationRead(String id) =>
      _patch('buyer/notifications/${Uri.encodeComponent(id)}/read', const {});

  Future<Map<String, dynamic>> markNotificationUnread(String id) =>
      _patch('buyer/notifications/${Uri.encodeComponent(id)}/unread', const {});

  Future<Map<String, dynamic>> markAllNotificationsRead() =>
      _post('buyer/notifications/read-all', const {});

  Future<Map<String, dynamic>> hideNotification(String id) =>
      _delete('buyer/notifications/${Uri.encodeComponent(id)}');

  /// The website's "Buy now": one product, its chosen variant and quantity,
  /// priced by the backend. Unlike adding to the cart, this creates no cart
  /// row — the website's Buy now does not either.
  Future<Map<String, dynamic>> buyNowCheckout({
    required int productId,
    int? variantId,
    int qty = 1,
  }) {
    final params = <String>[
      'product_id=$productId',
      'qty=$qty',
      if (variantId != null) 'variant_id=$variantId',
    ];

    return _get('buyer/buy-now?${params.join('&')}');
  }

  /// Follow / unfollow a store (website's `store_follows` table).
  Future<Map<String, dynamic>> followStore(int sellerId) =>
      _post('buyer/stores/$sellerId/follow', const {});

  /// Opens the buyer's thread with a store, creating it like the website.
  Future<Map<String, dynamic>> chatWithStore(int sellerId, {int? productId}) =>
      _post('buyer/stores/$sellerId/chat', {
        if (productId != null) 'product_id': productId,
      });

  /// The buyer's inbox: one row per store, newest activity first. The same
  /// threads the website's /messages page lists and the seller replies in.
  Future<Map<String, dynamic>> chatInbox() => _get('buyer/messages');

  /// One thread's newest page of messages. `read: true` marks it read, like
  /// opening the thread on the website.
  Future<Map<String, dynamic>> chatThread(
    int conversationId, {
    bool read = false,
  }) =>
      _get('buyer/messages/$conversationId/thread${read ? '?read=1' : ''}');

  /// Sends text and/or the card of a product the buyer bought from the store.
  /// The backend rejects a product that store does not sell.
  Future<Map<String, dynamic>> sendChatMessage(
    int conversationId, {
    String? body,
    int? productId,
  }) =>
      _post('buyer/messages/$conversationId', {
        if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
        if (productId != null) 'product_id': productId,
      });

  /// Public landing rows. These answer even when the buyer is signed out, so
  /// the token is attached only when there is one.
  Future<List<Map<String, dynamic>>> _catalogProducts(
      String path, int limit) async {
    final url = '${await _base()}/$path?limit=$limit';
    final token = await _token();

    late final http.Response response;
    try {
      response = await http.get(
        Uri.parse(url),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw BuyerApiException('No answer from $url. Is the server running?');
    } on http.ClientException catch (error) {
      debugPrint('Nuvora API: $error ($url)');
      throw BuyerApiException('Cannot reach $url. Check your connection.');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw BuyerApiException(
        'Could not read the product list (HTTP ${response.statusCode}).',
        response.statusCode,
      );
    }

    if (response.statusCode >= 400) {
      throw BuyerApiException(
        decoded is Map
            ? (decoded['message']?.toString() ?? 'Could not load products.')
            : 'Could not load products.',
        response.statusCode,
      );
    }

    if (decoded is! Map || decoded['products'] is! List) {
      throw BuyerApiException('Unexpected response from $url.');
    }

    return [
      for (final item in decoded['products'] as List)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /* ── Requests ── */

  /// A public read (a detail page, a store feed) that still sends the buyer's
  /// token when one is stored, so personalised fields such as
  /// `in_wishlist` and `following` are correct.
  Future<Map<String, dynamic>> _publicGet(String path) async {
    final url = '${await _base()}/$path';
    final token = await _token();

    return _guard(url, () async {
      return http.get(
        Uri.parse(url),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      );
    });
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final url = '${await _base()}/$path';
    return _guard(
      url,
      () async =>
          http.get(Uri.parse(url), headers: await _authHeaders(json: false)),
    );
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
  }) async {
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

  /// A form request with optional photo files (reviews, return evidence).
  ///
  /// `PUT` is sent as `POST` with `_method=PUT`, because PHP does not parse a
  /// multipart body for a real PUT. Laravel's method spoofing handles it.
  Future<Map<String, dynamic>> _multipart(
    String path,
    Map<String, dynamic> fields, {
    List<BuyerUpload> files = const [],
    String method = 'POST',
  }) async {
    final url = '${await _base()}/$path';
    final request =
        http.MultipartRequest(method == 'PUT' ? 'POST' : method, Uri.parse(url))
          ..headers.addAll(await _authHeaders(json: false));

    fields.forEach((key, value) => request.fields[key] = value.toString());
    if (method == 'PUT') request.fields['_method'] = 'PUT';

    for (final file in files) {
      request.files.add(
        http.MultipartFile.fromBytes('photos', file.bytes, filename: file.name),
      );
    }

    return _guard(url, () async {
      final streamed = await request.send();
      return http.Response.fromStream(streamed);
    });
  }

  Future<Map<String, dynamic>> _patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    final url = '${await _base()}/$path';
    return _guard(
      url,
      () async => http.patch(
        Uri.parse(url),
        headers: await _authHeaders(),
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    final url = '${await _base()}/$path';
    return _guard(
      url,
      () async => http.put(
        Uri.parse(url),
        headers: await _authHeaders(),
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> _delete(String path) async {
    final url = '${await _base()}/$path';
    return _guard(
      url,
      () async =>
          http.delete(Uri.parse(url), headers: await _authHeaders(json: false)),
    );
  }

  /// Address lookups (`address/provinces`, …) answer with a plain JSON array,
  /// which [_body] cannot read, so they go through this instead.
  Future<List<Map<String, dynamic>>> getList(
    String path, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final url = '${await _base()}/$path';

    late final http.Response response;
    try {
      response = await http
          .get(Uri.parse(url), headers: const {'Accept': 'application/json'})
          .timeout(timeout);
    } on TimeoutException {
      throw BuyerApiException(
        'No answer from $url after ${timeout.inSeconds}s. Is the server '
        'running?',
      );
    } on http.ClientException catch (error) {
      debugPrint('Nuvora API: $error ($url)');
      throw BuyerApiException('Cannot reach $url. Check your connection.');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw BuyerApiException(
        'Could not read the address list (HTTP ${response.statusCode}).',
        response.statusCode,
      );
    }

    if (response.statusCode >= 400) {
      final message = decoded is Map
          ? (decoded['error']?.toString() ?? decoded['message']?.toString())
          : null;
      throw BuyerApiException(
        message ?? 'Request failed (HTTP ${response.statusCode}).',
        response.statusCode,
      );
    }
    if (decoded is! List) {
      throw BuyerApiException('Unexpected response from $url.');
    }

    return [
      for (final item in decoded)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Registration and OTP calls, which need no token.
  Future<Map<String, dynamic>> _request(
    String path,
    Map<String, String> fields, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final url = '${await _base()}/$path';
    return _guard(
      url,
      () async =>
          http.post(Uri.parse(url), headers: _jsonHeaders, body: jsonEncode(fields)),
      timeout: timeout,
    );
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
      throw BuyerApiException(
        'No answer from $url after ${timeout.inSeconds}s. Is '
        '`php artisan serve --host=0.0.0.0` still running?',
      );
    } on http.ClientException catch (error) {
      debugPrint('Nuvora API: $error ($url)');
      throw BuyerApiException(
        'Cannot reach $url. Check the server is running with --host=0.0.0.0, '
        'that this phone and the PC share the same Wi-Fi, and that Windows '
        'Firewall allows port ${Uri.parse(url).port}.',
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
      throw const BuyerApiException('Please sign in again.', 401);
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
      throw BuyerApiException(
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
      throw BuyerApiException(
        message ?? 'Request failed. Please try again.',
        response.statusCode,
      );
    }

    return data;
  }
}
