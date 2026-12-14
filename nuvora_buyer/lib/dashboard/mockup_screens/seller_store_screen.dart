// ============================================================
// seller_store_screen.dart
// The buyer app's store page — the mobile version of the website's
// Seller Profile (/stores/{id}).
//
// Every number, photo and product comes from the same existing
// endpoints the website store page uses:
//   GET /stores/{id}/stats      → profile, stats, following
//   GET /stores/{id}/extra      → logo, banner, tagline, about, policies
//   GET /stores/{id}/products   → the store's approved products
//   GET /api/stores/{id}/vouchers → the store's live vouchers
//
// Navigation lives in core/navigation/buyer_nav_bar.dart:
//   BuyerPageScaffold, openBuyerProduct(), buyerMessagesRoute().
// ============================================================

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';

// ── Design tokens ───────────────────────────────────────────
class _C {
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const containerLow = Color(0xFFF6F3F2);
  static const container = Color(0xFFF0EDED);
  static const primary = Color(0xFF012114);
  static const forest = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const amber = Color(0xFFFABC4D);
  static const amberSoft = Color(0xFFFDE8B3);
  static const tertiary = Color(0xFF281900);
  static const error = Color(0xFFBA1A1A);
}

TextStyle _serif(double size, {FontWeight weight = FontWeight.w600}) =>
    GoogleFonts.playfairDisplay(
      fontSize: size,
      fontWeight: weight,
      color: _C.primary,
      height: 1.25,
    );

TextStyle _sans(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _C.onSurfaceVariant,
  double? height,
}) =>
    GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

String _money(num value) {
  final fixed =
      value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
  final parts = fixed.split('.');
  final digits = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '₱$buffer${parts.length > 1 ? '.${parts[1]}' : ''}';
}

int _soldOf(Map<String, dynamic> product) {
  final raw = product['sold_count'] ?? product['sold'];
  return raw is num ? raw.toInt() : 0;
}

String _soldShort(int sold) {
  if (sold <= 0) return '';
  if (sold >= 1000) {
    final k = sold / 1000;
    return '${k.toStringAsFixed(1)}k pcs sold';
  }
  return '$sold pcs sold';
}

/// Store images can be a storage path, an absolute URL or a base64 data
/// URL. [BuyerProductImage] loads all three, so a store that saved its
/// logo or banner inline still shows the same artwork as the website.
String? _imageUrl(Object? raw) {
  final value = (raw ?? '').toString().trim();
  if (value.isEmpty || value == 'null') return null;
  return value;
}

String _text(Object? value) {
  final text = (value ?? '').toString().trim();
  return text == 'null' ? '' : text;
}

class MockupSellerStoreScreen extends StatefulWidget {
  const MockupSellerStoreScreen({
    super.key,
    this.sellerId,
    this.storeName,
    this.fromTab,
  });

  /// The seller id (the id the website uses in `/stores/{id}`).
  final int? sellerId;

  /// The tab the buyer came from, kept highlighted in the bottom bar.
  final BuyerTab? fromTab;

  /// Shown as the page title while the real profile loads.
  final String? storeName;

  @override
  State<MockupSellerStoreScreen> createState() =>
      _MockupSellerStoreScreenState();
}

class _MockupSellerStoreScreenState extends State<MockupSellerStoreScreen> {
  Map<String, dynamic> _profile = const {};
  Map<String, dynamic> _extra = const {};
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _products = const [];
  List<Map<String, dynamic>> _vouchers = const [];

  bool _loading = true;
  bool _notFound = false;
  String? _error;
  bool _following = false;
  bool _owner = false;
  bool _followBusy = false;
  int _tab = 0;

  static const _tabs = ['Shop', 'About', 'Reviews', 'Policies'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.sellerId ?? 0;

    if (id <= 0) {
      setState(() {
        _loading = false;
        _notFound = true;
        _error = 'This store is no longer available.';
      });
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _notFound = false;
      });
    }

    try {
      final summary = await BuyerApi.instance.storeSummary(id);

      final profile = summary['store'] is Map
          ? Map<String, dynamic>.from(summary['store'] as Map)
          : <String, dynamic>{};
      final stats = summary['stats'] is Map
          ? Map<String, dynamic>.from(summary['stats'] as Map)
          : <String, dynamic>{};
      final following = summary['following'] == true;
      final owner = summary['is_owner'] == true;

      var extra = <String, dynamic>{};
      try {
        final response = await BuyerApi.instance.storeExtra(id);
        if (response['store'] is Map) {
          extra = Map<String, dynamic>.from(response['store'] as Map);
        }
      } catch (_) {
        // The extra settings are optional (a store may not have any yet).
      }

      var products = <Map<String, dynamic>>[];
      try {
        final response = await BuyerApi.instance.storeProducts(id);
        final rows = response['products'];
        if (rows is List) {
          products = [
            for (final row in rows)
              if (row is Map) Map<String, dynamic>.from(row),
          ];
        }
      } catch (_) {
        // Shown as the "no products" state instead of failing the page.
      }

      var vouchers = <Map<String, dynamic>>[];
      try {
        vouchers = await BuyerApi.instance.storeVouchers(id);
      } catch (_) {
        // Vouchers are optional.
      }

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _stats = stats;
        _extra = extra;
        _products = products;
        _vouchers = vouchers;
        _following = following;
        _owner = owner;
        _loading = false;
        _error = null;
        _notFound = false;
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notFound = error.statusCode == 404;
        _error = error.statusCode == 404
            ? 'This store is no longer available.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load this store. Check your connection.';
      });
    }
  }

  // ── Profile helpers ────────────────────────────────────────

  String get _name {
    final fromExtra = _text(_extra['name']);
    if (fromExtra.isNotEmpty) return fromExtra;
    final fromProfile = _text(_profile['name']);
    if (fromProfile.isNotEmpty) return fromProfile;
    return _text(widget.storeName).isEmpty
        ? 'NUVORA Store'
        : _text(widget.storeName);
  }

  String get _initials {
    final profileInitials = _text(_profile['initials']);
    final value = profileInitials.isNotEmpty
        ? profileInitials
        : _text(_extra['initials']);
    if (value.isNotEmpty) return value;
    final parts = _name.trim().split(RegExp(r'\s+'));
    final letters =
        parts.take(2).map((part) => part.isEmpty ? '' : part[0]).join();
    return letters.isEmpty ? 'N' : letters.toUpperCase();
  }

  bool get _verified =>
      _profile['verified'] == true || _extra['verified'] == true;

  String get _tagline {
    final extraTagline = _text(_extra['tagline']);
    return extraTagline.isNotEmpty ? extraTagline : _text(_profile['tagline']);
  }

  String get _location {
    final extraLocation = _text(_extra['location']);
    return extraLocation.isNotEmpty
        ? extraLocation
        : _text(_profile['city']);
  }

  String get _joined => _text(_profile['joined_label']);
  String get _shipping => _text(_profile['shipping_label']);
  bool get _storeOpen => _extra['store_open'] != false;

  String _statLabel(String key, {bool percent = false, bool money = false}) {
    final value = _stats[key];
    if (value is! num) return '—';
    if (money) return _money(value);
    if (percent) return '${value.toStringAsFixed(0)}%';
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
  }

  int get _followers => (_stats['followers'] as num?)?.toInt() ?? 0;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        ),
      );
  }

  Future<void> _toggleFollow() async {
    final id = widget.sellerId ?? 0;
    if (id <= 0 || _followBusy) return;

    setState(() => _followBusy = true);
    try {
      final result = await BuyerApi.instance.followStore(id);
      if (!mounted) return;
      setState(() {
        _following = result['following'] == true;
        final followers = result['followers'];
        if (followers is num) {
          _stats = Map<String, dynamic>.from(_stats)
            ..['followers'] = followers.toInt();
        }
      });
      _snack(_text(result['message']).isEmpty
          ? (_following ? 'Following this store.' : 'Unfollowed this store.')
          : _text(result['message']));
    } on BuyerApiException catch (error) {
      _snack(error.statusCode == 401
          ? 'Please sign in to follow this store.'
          : error.message);
    } catch (_) {
      _snack('Could not update your follow.');
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _chatNow() async {
    final id = widget.sellerId ?? 0;
    if (id <= 0) return;

    try {
      await BuyerApi.instance.chatWithStore(id);
      if (!mounted) return;
      _snack('Conversation started with $_name.');
      Navigator.of(context).push(buyerMessagesRoute());
    } on BuyerApiException catch (error) {
      _snack(error.statusCode == 401
          ? 'Please sign in to chat with this store.'
          : error.message);
    } catch (_) {
      _snack('Could not start the chat.');
    }
  }

  // ── Build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return BuyerPageScaffold(
      title: _loading
          ? (_text(widget.storeName).isEmpty
              ? 'Store'
              : _text(widget.storeName))
          : _name,
      subtitle: _verified ? 'Official Store' : _location,
      current: widget.fromTab,
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _C.forest));
    }

    if (_error != null) {
      return _buildUnavailable();
    }

    return RefreshIndicator(
      color: _C.forest,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _buildHeader(),
          _buildStats(),
          _buildTabs(),
          if (_tab == 0) _buildShopTab(),
          if (_tab == 1) _buildAboutTab(),
          if (_tab == 2) _buildReviewsTab(),
          if (_tab == 3) _buildPoliciesTab(),
        ],
      ),
    );
  }

  Widget _buildUnavailable() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: _C.container,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.storefront_outlined,
                  size: 38, color: _C.outline),
            ),
            const SizedBox(height: 18),
            Text(
              _notFound ? 'This store is no longer available' : 'Could not load this store',
              textAlign: TextAlign.center,
              style: _serif(21),
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: _sans(13, height: 1.5),
            ),
            const SizedBox(height: 20),
            if (!_notFound)
              TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text('Try again',
                    style: _sans(13, weight: FontWeight.w700, color: _C.forest)),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text('Go back',
                  style: _sans(13, weight: FontWeight.w700, color: _C.forest)),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────

  Widget _buildHeader() {
    final banner = _imageUrl(_extra['banner_url']);
    final logo = _imageUrl(_extra['logo_url']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 150,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1D3A2C), _C.forest, _C.primary],
                  ),
                ),
              ),
              if (banner != null)
                BuyerProductImage(
                  url: banner,
                  iconSize: 0,
                  showProgress: false,
                  backgroundColor: Colors.transparent,
                ),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -34),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _C.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14173628),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _C.secondary.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _C.outlineVariant.withValues(alpha: 0.6),
                              ),
                            ),
                            child: logo != null
                                ? BuyerProductImage(
                                    url: logo,
                                    iconSize: 20,
                                    showProgress: false,
                                    backgroundColor: Colors.transparent,
                                  )
                                : Text(
                                    _initials,
                                    style: _sans(17,
                                        weight: FontWeight.w800,
                                        color: _C.forest),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        _name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: _serif(20),
                                      ),
                                    ),
                                    if (_verified) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _C.secondary
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.verified_rounded,
                                                size: 12, color: _C.secondary),
                                            const SizedBox(width: 3),
                                            Text('Official Store',
                                                style: _sans(9,
                                                    weight: FontWeight.w800,
                                                    color: _C.secondary)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (_tagline.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(_tagline,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: _sans(12, height: 1.45)),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  [
                                    if (_location.isNotEmpty) _location,
                                    if (_joined.isNotEmpty) 'Joined $_joined',
                                    if (_shipping.isNotEmpty) _shipping,
                                  ].join(' · '),
                                  style: _sans(11, color: _C.outline),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!_storeOpen) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: _C.amberSoft.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'This store is temporarily closed. Orders and chats are paused until it reopens.',
                            style: _sans(11,
                                weight: FontWeight.w600, color: _C.tertiary),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (!_owner) ...[
                            OutlinedButton(
                              onPressed: _followBusy ? null : _toggleFollow,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _C.forest,
                                side: BorderSide(
                                  color: _following
                                      ? _C.forest
                                      : _C.outlineVariant,
                                ),
                                backgroundColor:
                                    _following ? _C.forest : Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              child: Text(
                                _following ? 'Following' : 'Follow',
                                style: _sans(12,
                                    weight: FontWeight.w700,
                                    color: _following
                                        ? Colors.white
                                        : _C.forest),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: _chatNow,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _C.forest,
                                side: BorderSide(
                                    color: _C.outlineVariant
                                        .withValues(alpha: 0.8)),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded,
                                      size: 15),
                                  const SizedBox(width: 5),
                                  Text('Chat now',
                                      style: _sans(12,
                                          weight: FontWeight.w700,
                                          color: _C.forest)),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$_followers followers',
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _sans(11, color: _C.outline),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStats() {
    final items = <MapEntry<String, String>>[
      MapEntry('Store rating', _statLabel('rating')),
      MapEntry('Products', _statLabel('products')),
      MapEntry('Followers', _statLabel('followers')),
      MapEntry('Response rate', _statLabel('response_rate', percent: true)),
      MapEntry('On-time shipping', _statLabel('on_time_rate', percent: true)),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in items)
              Container(
                width: 100,
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                decoration: BoxDecoration(
                  color: _C.card,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: _C.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: Column(
                  children: [
                    Text(item.value,
                        style: _sans(15,
                            weight: FontWeight.w800, color: _C.primary)),
                    const SizedBox(height: 3),
                    Text(item.key,
                        textAlign: TextAlign.center,
                        style: _sans(9, height: 1.2, color: _C.outline)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  margin: EdgeInsets.only(right: i == _tabs.length - 1 ? 0 : 6),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _tab == i ? _C.forest : _C.containerLow,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _tab == i ? _C.forest : _C.outlineVariant,
                    ),
                  ),
                  child: Text(
                    _tabs[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _sans(11,
                        weight: FontWeight.w700,
                        color: _tab == i ? Colors.white : _C.onSurfaceVariant),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Shop ───────────────────────────────────────────────────

  Widget _buildShopTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_vouchers.isNotEmpty) _buildVouchers(),
        if (_products.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Column(
              children: [
                const Icon(Icons.inventory_2_outlined,
                    size: 40, color: _C.outlineVariant),
                const SizedBox(height: 10),
                Text('No products listed yet',
                    style: _sans(14,
                        weight: FontWeight.w700, color: _C.primary)),
                const SizedBox(height: 4),
                Text(
                  'This store has no approved products right now. Pull down to refresh.',
                  textAlign: TextAlign.center,
                  style: _sans(12, height: 1.5),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final columns = width >= 900
                    ? 4
                    : (width >= 620 ? 3 : 2);
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _products.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.62,
                  ),
                  itemBuilder: (_, i) => _buildProductCard(_products[i]),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildVouchers() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text('Store vouchers',
                style:
                    _sans(13, weight: FontWeight.w800, color: _C.primary)),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              itemCount: _vouchers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final voucher = _vouchers[i];
                final offer = _text(voucher['offer_text']).isEmpty
                    ? (_text(voucher['discount_label']).isEmpty
                        ? _text(voucher['title'])
                        : _text(voucher['discount_label']))
                    : _text(voucher['offer_text']);
                final code = _text(voucher['code']);
                final minSpend = _text(voucher['min_spend_label']);

                return Container(
                  width: 200,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _C.amberSoft.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _C.amber.withValues(alpha: 0.7)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer.isEmpty ? 'Store voucher' : offer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _sans(12,
                            weight: FontWeight.w800, color: _C.tertiary),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        code.isEmpty ? 'Voucher' : 'Code: $code',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _sans(10,
                            weight: FontWeight.w600, color: _C.tertiary),
                      ),
                      if (minSpend.isNotEmpty)
                        Text(minSpend,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                _sans(9, color: _C.onSurfaceVariant)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final id = (product['id'] as num?)?.toInt() ?? 0;
    final name = _text(product['name']);
    final price = (product['price'] as num?)?.toDouble() ?? 0;
    final compare = (product['compare_at_price'] as num?)?.toDouble() ?? 0;
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;
    final stock = (product['stock'] as num?)?.toInt() ?? 0;

    return GestureDetector(
      onTap: id > 0
          ? () => openBuyerProduct(context, id, from: widget.fromTab)
          : null,
      child: Container(
        decoration: BoxDecoration(
          color: _C.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(14)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    BuyerProductImage(
                      url: product['image'],
                      label: name,
                      iconSize: 28,
                    ),
                    if (discount > 0)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: _C.error,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('-$discount%',
                              style: _sans(9,
                                  weight: FontWeight.w800,
                                  color: Colors.white)),
                        ),
                      ),
                    if (stock <= 0)
                      Container(
                        color: Colors.black.withValues(alpha: 0.45),
                        alignment: Alignment.center,
                        child: Text('Out of stock',
                            style: _sans(11,
                                weight: FontWeight.w800,
                                color: Colors.white)),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _sans(12,
                        weight: FontWeight.w600,
                        color: _C.primary,
                        height: 1.35),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(_money(price),
                          style: _sans(14,
                              weight: FontWeight.w800, color: _C.forest)),
                      if (compare > 0) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _money(compare),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _sans(10, color: _C.outline).copyWith(
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_soldOf(product) > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      _soldShort(_soldOf(product)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(9, color: _C.outline, height: 1.1),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── About ──────────────────────────────────────────────────

  Widget _buildAboutTab() {
    final story = _text(_extra['brand_story']);
    final highlights = _extra['highlights'];
    final gallery = _extra['gallery'];
    final info = <MapEntry<String, String>>[
      if (_location.isNotEmpty) MapEntry('Location', _location),
      if (_joined.isNotEmpty) MapEntry('Joined', _joined),
      if (_shipping.isNotEmpty) MapEntry('Shipping', _shipping),
      if (_text(_extra['item_condition']).isNotEmpty)
        MapEntry('Item condition', _text(_extra['item_condition'])),
    ];

    final galleryUrls = <String>[
      if (gallery is List)
        for (final row in gallery)
          if (_imageUrl(row) != null) _imageUrl(row)!,
    ];

    if (story.isEmpty && highlights == null && galleryUrls.isEmpty && info.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        child: Text(
          'This store has not added an About section yet.',
          textAlign: TextAlign.center,
          style: _sans(12, height: 1.5),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (story.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _C.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('About the store', style: _serif(17)),
                  const SizedBox(height: 8),
                  Text(story, style: _sans(12, height: 1.6)),
                ],
              ),
            ),
          if (highlights is List && highlights.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _C.containerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _C.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Highlights',
                      style:
                          _sans(12, weight: FontWeight.w800, color: _C.primary)),
                  const SizedBox(height: 6),
                  for (final row in highlights)
                    if (_text(row).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle_outline_rounded,
                                size: 14, color: _C.secondary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(_text(row),
                                  style: _sans(12, height: 1.45)),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
          if (galleryUrls.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: galleryUrls.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 110,
                    height: 110,
                    child: BuyerProductImage(url: galleryUrls[i], iconSize: 22),
                  ),
                ),
              ),
            ),
          ],
          if (info.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: _C.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < info.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        border: i == info.length - 1
                            ? null
                            : Border(
                                bottom: BorderSide(
                                  color: _C.outlineVariant
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 120,
                            child: Text(info[i].key,
                                style: _sans(12, color: _C.outline)),
                          ),
                          Expanded(
                            child: Text(info[i].value,
                                style: _sans(12,
                                    weight: FontWeight.w600,
                                    color: _C.primary)),
                          ),
                        ],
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

  // ── Reviews ────────────────────────────────────────────────

  Widget _buildReviewsTab() {
    final rating = (_stats['rating'] as num?)?.toDouble();
    final reviews = (_stats['reviews'] as num?)?.toInt() ?? 0;

    if (rating == null || reviews == 0) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        child: Column(
          children: [
            const Icon(Icons.star_border_rounded,
                size: 42, color: _C.outlineVariant),
            const SizedBox(height: 10),
            Text('No reviews yet',
                style: _sans(14, weight: FontWeight.w700, color: _C.primary)),
            const SizedBox(height: 4),
            Text(
              'This store has not received any buyer reviews yet.',
              textAlign: TextAlign.center,
              style: _sans(12, height: 1.5),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _C.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Text(rating.toStringAsFixed(1),
                style: _sans(30, weight: FontWeight.w800, color: _C.primary)),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: List.generate(5, (i) {
                    final diff = rating - i;
                    return Icon(
                      diff >= 0.75
                          ? Icons.star_rounded
                          : (diff >= 0.25
                              ? Icons.star_half_rounded
                              : Icons.star_outline_rounded),
                      size: 16,
                      color: _C.amber,
                    );
                  }),
                ),
                const SizedBox(height: 4),
                Text('$reviews ${reviews == 1 ? 'review' : 'reviews'}',
                    style: _sans(12)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Policies ───────────────────────────────────────────────

  Widget _buildPoliciesTab() {
    final rows = <MapEntry<String, String>>[
      if (_text(_extra['handling_days']).isNotEmpty)
        MapEntry('Handling time',
            '${_text(_extra['handling_days'])} day(s)'),
      if (_text(_extra['return_window_days']).isNotEmpty)
        MapEntry('Return window',
            '${_text(_extra['return_window_days'])} day(s)'),
      if (_text(_extra['item_condition']).isNotEmpty)
        MapEntry('Item condition', _text(_extra['item_condition'])),
      if (_text(_extra['authenticity']).isNotEmpty)
        MapEntry('Authenticity', _text(_extra['authenticity'])),
      if (_text(_extra['care_instructions']).isNotEmpty)
        MapEntry('Care instructions', _text(_extra['care_instructions'])),
      if (_shipping.isNotEmpty) MapEntry('Shipping', _shipping),
    ];

    final faqs = _extra['public_faqs'];

    if (rows.isEmpty && faqs is! List) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        child: Text(
          'This store has not published its policies yet.',
          textAlign: TextAlign.center,
          style: _sans(12, height: 1.5),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rows.isNotEmpty)
            Container(
              decoration: BoxDecoration(
                color: _C.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        border: i == rows.length - 1
                            ? null
                            : Border(
                                bottom: BorderSide(
                                  color: _C.outlineVariant
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 130,
                            child: Text(rows[i].key,
                                style: _sans(12, color: _C.outline)),
                          ),
                          Expanded(
                            child: Text(rows[i].value,
                                style: _sans(12,
                                    weight: FontWeight.w600,
                                    color: _C.primary)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (faqs is List && faqs.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Frequently asked',
                style: _sans(13, weight: FontWeight.w800, color: _C.primary)),
            const SizedBox(height: 8),
            for (final faq in faqs)
              if (faq is Map && _text(faq['question']).isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _C.containerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: _C.outlineVariant.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_text(faq['question']),
                          style: _sans(12,
                              weight: FontWeight.w700, color: _C.primary)),
                      if (_text(faq['answer']).isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(_text(faq['answer']),
                            style: _sans(12, height: 1.5)),
                      ],
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}
