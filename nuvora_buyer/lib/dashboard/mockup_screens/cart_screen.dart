// ============================================================
// cart_screen.dart
// The buyer's real cart: the same `cart_items` rows, the same
// prices, stock and warnings the website's /cart page shows.
//
// Signed in  -> GET/PATCH/DELETE /api/buyer/cart (the website's
//               own CartController, reached with the app token).
// Signed out -> a device guest cart that is merged into the
//               account cart on sign-in (POST /api/buyer/cart/sync).
//
// Selection, voucher preview and totals are calculated the way the
// website's nuvora-cart.js calculates them: shipping is ₱0.00 in the
// cart, the voucher discount comes from the backend, and the total
// is max(0, subtotal + shipping - discount).
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api/buyer_api.dart';
import '../../core/data/buyer_guest_cart.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';
import '../../core/widgets/buyer_top_actions.dart';
import 'checkout_screen.dart';
import 'mockup_widgets.dart';

// ── Design tokens ───────────────────────────────────────────
class _C {
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const containerLow = Color(0xFFF6F3F2);
  static const container = Color(0xFFF0EDED);
  static const containerHigh = Color(0xFFEAE7E7);
  static const primary = Color(0xFF012114);
  static const forest = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const error = Color(0xFFBA1A1A);
  static const amber = Color(0xFF8A5A00);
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
  double? letterSpacing,
}) =>
    GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

String _money(num value) {
  final hasCents = value % 1 != 0;
  final parts = value.toStringAsFixed(hasCents ? 2 : 0).split('.');
  final digits = parts.first;
  final buffer = StringBuffer();

  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }

  return '₱$buffer${parts.length > 1 ? '.${parts.last}' : ''}';
}

class MockupCartScreen extends StatefulWidget {
  const MockupCartScreen({super.key});

  @override
  State<MockupCartScreen> createState() => _MockupCartScreenState();
}

class _MockupCartScreenState extends State<MockupCartScreen>
    with WidgetsBindingObserver {
  final TextEditingController _voucherCtrl = TextEditingController();

  List<Map<String, dynamic>> _items = const [];
  final Set<String> _selected = <String>{};
  final Set<String> _busy = <String>{};

  bool _loading = true;
  bool _guest = false;
  bool _selectionReady = false;
  String? _error;

  String? _voucherCode;
  double _voucherDiscount = 0;
  String? _voucherMessage;
  bool _voucherOk = false;
  bool _voucherBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voucherCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to the app is the same as "screen focus": the backend
    // cart is the source of truth, so show its latest state.
    if (state == AppLifecycleState.resumed) _load(silent: true);
  }

  /* ── Loading ─────────────────────────────────────────────── */

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final signedIn = await BuyerApi.instance.hasSession();
      List<Map<String, dynamic>> items;

      if (signedIn) {
        final data = await BuyerApi.instance.cart();
        final rows = data['items'];
        items = [
          for (final row in (rows is List ? rows : const []))
            if (row is Map) Map<String, dynamic>.from(row),
        ]..sort((a, b) {
            final aId = (a['cart_item_id'] as num?)?.toInt() ?? 0;
            final bId = (b['cart_item_id'] as num?)?.toInt() ?? 0;
            return aId.compareTo(bId);
          });
      } else {
        final entries = await BuyerGuestCart.items();
        items = await Future.wait(entries.map(_guestLine));
      }

      if (!mounted) return;

      final availableKeys = <String>{};
      for (final item in items) {
        if (item['available'] != false) availableKeys.add(_lineKey(item));
      }

      if (!_selectionReady) {
        _selected
          ..clear()
          ..addAll(availableKeys);
        _selectionReady = true;
      } else {
        _selected.removeWhere((key) => !availableKeys.contains(key));
      }

      setState(() {
        _items = items;
        _guest = !signedIn;
        _loading = false;
        _error = null;
      });

      unawaited(BuyerNavCounts.refresh());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is BuyerApiException
            ? error.message
            : 'Could not load your cart. Check your connection.';
      });
    }
  }

  /// Builds a cart-shaped line for a guest item from the live product.
  /// Prices, stock and the photo always come from the catalogue, never
  /// from anything cached on the device.
  Future<Map<String, dynamic>> _guestLine(Map<String, dynamic> entry) async {
    final productId = (entry['product_id'] as num?)?.toInt() ?? 0;
    final variantId = (entry['variant_id'] as num?)?.toInt();
    final qty = (entry['qty'] as num?)?.toInt() ?? 1;

    try {
      final data = await BuyerApi.instance.productDetail(productId);
      final product = data['product'] is Map
          ? Map<String, dynamic>.from(data['product'] as Map)
          : <String, dynamic>{};

      final store = product['store'] is Map
          ? Map<String, dynamic>.from(product['store'] as Map)
          : <String, dynamic>{};

      Map<String, dynamic>? variant;
      if (variantId != null && product['variants'] is List) {
        for (final row in product['variants'] as List) {
          if (row is Map && (row['id'] as num?)?.toInt() == variantId) {
            variant = Map<String, dynamic>.from(row);
            break;
          }
        }
      }

      final images = product['images'];
      final image = images is List && images.isNotEmpty && images.first is Map
          ? (images.first as Map)['url']
          : product['image'];

      final price = (variant?['price'] as num?)?.toDouble() ??
          (product['price'] as num?)?.toDouble() ??
          0;
      final stock = (variant?['stock'] as num?)?.toInt() ??
          (product['stock'] as num?)?.toInt() ??
          0;

      return {
        'guest': true,
        'cart_item_id': 0,
        'product_id': productId,
        'variant_id': variantId,
        'seller_id': (store['id'] as num?)?.toInt() ?? 0,
        'seller_name': (store['name'] ?? 'NUVORA Store').toString(),
        'name': (product['name'] ?? 'Product').toString(),
        'color': variant?['color'],
        'size': variant?['size'],
        'sku': variant?['sku'] ?? product['sku'],
        'qty': qty,
        'price': price,
        'image': image,
        'available': stock > 0,
        'unavailable_reason': stock > 0 ? null : 'Out of stock.',
        'stock': stock,
        'price_changed': false,
      };
    } catch (_) {
      // The product was removed or the store stopped selling it. Keep the
      // line visible and removable, exactly like the web cart does.
      return {
        'guest': true,
        'cart_item_id': 0,
        'product_id': productId,
        'variant_id': variantId,
        'seller_id': 0,
        'seller_name': 'NUVORA Store',
        'name': 'Product removed',
        'color': null,
        'size': null,
        'sku': null,
        'qty': qty,
        'price': 0,
        'image': null,
        'available': false,
        'unavailable_reason': 'This product is no longer available.',
        'stock': 0,
        'price_changed': false,
      };
    }
  }

  /* ── Helpers ─────────────────────────────────────────────── */

  String _lineKey(Map<String, dynamic> item) {
    if (item['guest'] == true) {
      final productId = item['product_id'] ?? 0;
      final variantId = item['variant_id'] ?? 0;
      return 'g:$productId:$variantId';
    }
    return 'c:${item['cart_item_id'] ?? 0}';
  }

  int _qtyOf(Map<String, dynamic> item) =>
      (item['qty'] as num?)?.toInt() ?? 1;

  double _priceOf(Map<String, dynamic> item) =>
      (item['price'] as num?)?.toDouble() ?? 0;

  int _stockOf(Map<String, dynamic> item) =>
      (item['stock'] as num?)?.toInt() ?? 0;

  bool _isAvailable(Map<String, dynamic> item) => item['available'] != false;

  List<Map<String, dynamic>> get _selectedItems => [
        for (final item in _items)
          if (_selected.contains(_lineKey(item)) && _isAvailable(item)) item,
      ];

  double get _subtotal => _selectedItems.fold(
        0,
        (sum, item) => sum + _priceOf(item) * _qtyOf(item),
      );

  int get _selectedQty =>
      _selectedItems.fold(0, (sum, item) => sum + _qtyOf(item));

  /// The website's cart charges ₱0.00 shipping; the delivery fee is added
  /// on the checkout page. Same value here so both carts match.
  double get _shipping => 0;

  double get _discount {
    final discount = _voucherDiscount;
    return discount > _subtotal ? _subtotal : discount;
  }

  double get _total {
    final total = _subtotal + _shipping - _discount;
    return total < 0 ? 0 : total;
  }

  int get _warnings => _items.where((item) {
        return !_isAvailable(item) || item['price_changed'] == true;
      }).length;

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: _sans(12, weight: FontWeight.w600, color: Colors.white),
          ),
          backgroundColor: error ? _C.error : _C.forest,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        ),
      );
  }

  /* ── Cart actions ────────────────────────────────────────── */

  void _toggleItem(Map<String, dynamic> item, bool? checked) {
    final key = _lineKey(item);
    setState(() {
      if (checked == true) {
        _selected.add(key);
      } else {
        _selected.remove(key);
      }
    });
  }

  void _toggleAll() {
    final availableKeys = [
      for (final item in _items)
        if (_isAvailable(item)) _lineKey(item),
    ];

    final allSelected =
        availableKeys.isNotEmpty && availableKeys.every(_selected.contains);

    setState(() {
      if (allSelected) {
        _selected.removeAll(availableKeys);
      } else {
        _selected.addAll(availableKeys);
      }
    });
  }

  Future<void> _changeQty(Map<String, dynamic> item, int delta) async {
    final key = _lineKey(item);
    if (_busy.contains(key)) return;

    final current = _qtyOf(item);
    final next = current + delta;
    final stock = _stockOf(item);

    if (next < 1) return;
    if (stock > 0 && next > stock) {
      _snack('Maximum stock reached ($stock).');
      return;
    }

    setState(() => _busy.add(key));

    try {
      if (item['guest'] == true) {
        await BuyerGuestCart.setQty(
          (item['product_id'] as num).toInt(),
          (item['variant_id'] as num?)?.toInt(),
          next,
        );
      } else {
        final result = await BuyerApi.instance.updateCartItem(
          (item['cart_item_id'] as num).toInt(),
          next,
        );
        if (result['capped'] == true) {
          _snack('Adjusted to the maximum available stock.');
        }
      }

      await _load(silent: true);
    } on BuyerApiException catch (error) {
      _snack(error.message, error: true);
    } catch (_) {
      _snack('Could not update the quantity. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
      unawaited(BuyerNavCounts.refresh());
    }
  }

  Future<void> _remove(Map<String, dynamic> item) async {
    final key = _lineKey(item);
    if (_busy.contains(key)) return;

    setState(() => _busy.add(key));

    try {
      if (item['guest'] == true) {
        await BuyerGuestCart.remove(
          (item['product_id'] as num).toInt(),
          (item['variant_id'] as num?)?.toInt(),
        );
      } else {
        await BuyerApi.instance
            .removeCartItem((item['cart_item_id'] as num).toInt());
      }

      if (mounted) {
        setState(() {
          _selected.remove(key);
          _items = [
            for (final row in _items)
              if (_lineKey(row) != key) row,
          ];
        });
      }

      _snack('Item removed.');
      await _load(silent: true);
    } on BuyerApiException catch (error) {
      _snack(error.message, error: true);
    } catch (_) {
      _snack('Could not remove the item. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
      unawaited(BuyerNavCounts.refresh());
    }
  }

  /* ── Voucher ─────────────────────────────────────────────── */

  Future<void> _applyVoucher() async {
    final code = _voucherCtrl.text.trim();
    if (code.isEmpty) {
      setState(() {
        _voucherOk = false;
        _voucherMessage = 'Please enter a voucher code.';
      });
      return;
    }

    if (_guest) {
      setState(() {
        _voucherOk = false;
        _voucherMessage = 'Sign in to use a voucher.';
      });
      return;
    }

    final items = _selectedItems;
    if (items.isEmpty) {
      setState(() {
        _voucherOk = false;
        _voucherMessage = 'Select at least one item to use a voucher.';
      });
      return;
    }

    setState(() {
      _voucherBusy = true;
      _voucherMessage = null;
    });

    try {
      final result = await BuyerApi.instance.validateVoucher(code, [
        for (final item in items)
          {
            'id': (item['product_id'] as num?)?.toInt() ?? 0,
            'price': _priceOf(item),
            'qty': _qtyOf(item),
          },
      ]);

      if (!mounted) return;
      setState(() {
        _voucherBusy = false;
        _voucherOk = true;
        _voucherCode = result['code']?.toString() ?? code.toUpperCase();
        _voucherDiscount = (result['discount'] as num?)?.toDouble() ?? 0;
        _voucherMessage = result['message']?.toString() ?? 'Voucher applied.';
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _voucherBusy = false;
        _voucherOk = false;
        _voucherCode = null;
        _voucherDiscount = 0;
        _voucherMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _voucherBusy = false;
        _voucherOk = false;
        _voucherMessage = 'Could not check that voucher. Try again.';
      });
    }
  }

  void _clearVoucher() {
    setState(() {
      _voucherCode = null;
      _voucherDiscount = 0;
      _voucherMessage = null;
      _voucherOk = false;
      _voucherCtrl.clear();
    });
  }

  /* ── Checkout ────────────────────────────────────────────── */

  Future<void> _openCheckout() async {
    if (_selectedItems.isEmpty) return;

    if (_guest) {
      _snack('Please sign in to check out.');
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MockupCheckoutScreen(
          items: _selectedItems,
          voucherCode: _voucherCode,
          voucherDiscount: _discount,
        ),
      ),
    );

    // The cart may have changed while the buyer was checking out.
    if (mounted) await _load(silent: true);
  }

  Future<void> _openProduct(Map<String, dynamic> item) async {
    final productId = (item['product_id'] as num?)?.toInt() ?? 0;
    if (productId <= 0) return;

    await Navigator.of(context).push(
      buyerProductRoute(productId, from: BuyerTab.home),
    );
    if (mounted) await _load(silent: true);
  }

  /* ── Build ───────────────────────────────────────────────── */

  @override
  Widget build(BuildContext context) {
    final count = _items.length;

    return Scaffold(
      backgroundColor: _C.surface,
      appBar: AppBar(
        backgroundColor: _C.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _C.primary,
        automaticallyImplyLeading: false,
        centerTitle: false,
        titleSpacing: 16,
        toolbarHeight: 60,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Shopping Cart${count > 0 ? ' ($count)' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _serif(18),
            ),
            const SizedBox(height: 1),
            Text(
              _guest ? 'GUEST CART · SYNC ON SIGN-IN' : 'NUVORA CURATED',
              style: _sans(10,
                  weight: FontWeight.w500,
                  letterSpacing: 1.2,
                  color: _C.onSurfaceVariant),
            ),
          ],
        ),
        actions: const [
          BuyerTopActions(iconColor: _C.primary),
          SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        color: _C.forest,
        onRefresh: () => _load(silent: true),
        child: _buildBody(),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_loading && _error == null && _items.isNotEmpty)
            _buildCheckoutBar(),
          const BuyerNavBar(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return _buildSkeleton();
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          const Icon(Icons.cloud_off_rounded, size: 42, color: _C.secondary),
          const SizedBox(height: 12),
          Text('Cart could not load',
              textAlign: TextAlign.center, style: _serif(18)),
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(_error!, textAlign: TextAlign.center, style: _sans(12)),
          ),
          const SizedBox(height: 14),
          Center(
            child: FilledButton(
              onPressed: () => _load(),
              style: FilledButton.styleFrom(
                backgroundColor: _C.forest,
                minimumSize: const Size(120, 46),
                shape: const StadiumBorder(),
              ),
              child: Text('Retry',
                  style: _sans(13, weight: FontWeight.w600,
                      color: Colors.white)),
            ),
          ),
        ],
      );
    }

    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 40, 16, kBuyerNavBottomPadding),
        children: [
          MEmptyState(
            icon: Icons.shopping_cart_outlined,
            title: 'Your cart is empty',
            subtitle: 'Browse products and add them to your cart.',
            actionLabel: 'Shop Now',
            action: () => Navigator.pop(context),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, kBuyerNavBottomPadding),
      children: [
        if (_guest) _buildGuestBanner(),
        if (_warnings > 0) _buildWarningBanner(),
        _buildSelectAllRow(),
        ..._buildSellerGroups(),
        const SizedBox(height: 4),
        _buildVoucherCard(),
        const SizedBox(height: 12),
        _buildOrderSummary(),
      ],
    );
  }

  /// Loading skeleton: the same seller card and line shapes as the real
  /// list, so the page does not jump when the backend answers.
  Widget _buildSkeleton() {
    Widget bar({double width = double.infinity, double height = 12}) =>
        Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: _C.containerHigh,
            borderRadius: BorderRadius.circular(6),
          ),
        );

    return Semantics(
      label: 'Loading your cart',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, kBuyerNavBottomPadding),
        children: [
          for (var group = 0; group < 2; group++)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _C.card,
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: _C.forest.withValues(alpha: 0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      bar(width: 18, height: 18),
                      const SizedBox(width: 10),
                      bar(width: 140),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (var line = 0; line < 2; line++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: _C.container,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              bar(width: 180),
                              const SizedBox(height: 8),
                              bar(width: 100, height: 10),
                              const SizedBox(height: 8),
                              bar(width: 70, height: 10),
                              const SizedBox(height: 12),
                              bar(width: 90, height: 14),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (line == 0) const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
          Container(
            height: 96,
            decoration: BoxDecoration(
              color: _C.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.forest.withValues(alpha: 0.08)),
            ),
          ),
        ],
      ),
    );
  }

  // ── Banners ────────────────────────────────────────────────

  Widget _buildGuestBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.containerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.forest.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          const Icon(Icons.person_outline_rounded,
              size: 20, color: _C.forest),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You are shopping as a guest. Sign in and this cart is merged '
              'into your account, with no duplicates.',
              style: _sans(11.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarningBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3E2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.amber.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 20, color: _C.amber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _warnings == 1
                  ? '1 item in your cart needs attention. Check the warning '
                      'before checking out.'
                  : '$_warnings items in your cart need attention. Check the '
                      'warnings before checking out.',
              style: _sans(11.5, height: 1.4, color: _C.amber),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectAllRow() {
    final available = _items.where(_isAvailable).length;
    final selectedCount = _selected.length;
    final allSelected = available > 0 && selectedCount == available;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: allSelected,
              tristate: true,
              onChanged: (_) => _toggleAll(),
              activeColor: _C.forest,
              checkColor: Colors.white,
              side: const BorderSide(color: _C.outlineVariant, width: 1.5),
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Select all ($selectedCount of $available)',
              style: _sans(12, weight: FontWeight.w600, color: _C.primary),
            ),
          ),
          Text(
            '${_items.length} ${_items.length == 1 ? 'line' : 'lines'}',
            style: _sans(11, color: _C.outline),
          ),
        ],
      ),
    );
  }

  // ── Seller groups ──────────────────────────────────────────

  List<Widget> _buildSellerGroups() {
    final order = <String>[];
    final groups = <String, List<Map<String, dynamic>>>{};

    for (final item in _items) {
      final sellerId = item['seller_id']?.toString() ?? '0';
      final name = (item['seller_name'] ?? 'NUVORA Store').toString();
      final key = '$sellerId|$name';
      if (!groups.containsKey(key)) {
        groups[key] = <Map<String, dynamic>>[];
        order.add(key);
      }
      groups[key]!.add(item);
    }

    return [
      for (final key in order)
        _buildSellerGroup(
          (groups[key]!.first['seller_name'] ?? 'NUVORA Store').toString(),
          groups[key]!,
        ),
    ];
  }

  Widget _buildSellerGroup(String seller, List<Map<String, dynamic>> items) {
    final availableKeys = [
      for (final item in items)
        if (_isAvailable(item)) _lineKey(item),
    ];
    final selectedCount = availableKeys.where(_selected.contains).length;
    final bool? groupValue = selectedCount == availableKeys.length
        ? true
        : (selectedCount == 0 ? false : null);

    final sellerId = (items.first['seller_id'] as num?)?.toInt() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _C.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.forest.withValues(alpha: 0.1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A173628),
            blurRadius: 16,
            spreadRadius: -2,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            color: _C.containerLow.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    value: groupValue,
                    tristate: true,
                    onChanged: (_) {
                      setState(() {
                        if (selectedCount == availableKeys.length) {
                          _selected.removeAll(availableKeys);
                        } else {
                          _selected.addAll(availableKeys);
                        }
                      });
                    },
                    activeColor: _C.forest,
                    checkColor: Colors.white,
                    side:
                        const BorderSide(color: _C.outlineVariant, width: 1.5),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4)),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.storefront_outlined,
                    size: 18, color: _C.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: sellerId > 0
                        ? () => openBuyerStore(context, sellerId)
                        : null,
                    child: Text(
                      seller,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(12,
                          weight: FontWeight.w800,
                          color: _C.primary,
                          letterSpacing: 0.3),
                    ),
                  ),
                ),
                if (sellerId > 0)
                  TextButton(
                    onPressed: () => openBuyerStore(context, sellerId),
                    child: Text('Visit store',
                        style: _sans(10.5,
                            weight: FontWeight.w700, color: _C.secondary)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  _buildCartItem(items[i], last: i == items.length - 1),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartItem(Map<String, dynamic> item, {required bool last}) {
    final key = _lineKey(item);
    final available = _isAvailable(item);
    final checked = _selected.contains(key) && available;
    final busy = _busy.contains(key);
    final qty = _qtyOf(item);
    final stock = _stockOf(item);
    final price = _priceOf(item);

    final variant = [
      item['color'],
      item['size'],
    ].where((value) => (value ?? '').toString().trim().isNotEmpty).join(' · ');

    final stockLabel = !available
        ? (item['unavailable_reason'] ?? 'No longer available').toString()
        : stock <= 3
            ? 'Only $stock left'
            : '$stock in stock';

    return Container(
      margin: EdgeInsets.only(bottom: last ? 0 : 14),
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                    color: _C.containerHigh.withValues(alpha: 0.7)),
              ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: checked,
                onChanged:
                    available ? (value) => _toggleItem(item, value) : null,
                activeColor: _C.forest,
                checkColor: Colors.white,
                side: const BorderSide(color: _C.outlineVariant, width: 1.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () => _openProduct(item),
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: _C.container,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: _C.outlineVariant.withValues(alpha: 0.25)),
              ),
              clipBehavior: Clip.antiAlias,
              child: BuyerProductImage(
                url: item['image'],
                label: (item['name'] ?? '').toString(),
                iconSize: 26,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _openProduct(item),
                        child: Text(
                          (item['name'] ?? 'Product').toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _sans(13.5,
                              weight: FontWeight.w600,
                              color: available ? _C.primary : _C.outline,
                              height: 1.3),
                        ),
                      ),
                    ),
                    InkResponse(
                      onTap: busy ? null : () => _remove(item),
                      radius: 16,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: busy ? _C.outlineVariant : _C.outline,
                        ),
                      ),
                    ),
                  ],
                ),
                if (variant.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(variant,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(11, color: _C.outline)),
                ],
                if ((item['sku'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text('SKU: ${item['sku']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(10, color: _C.outline)),
                ],
                const SizedBox(height: 3),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        stockLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _sans(
                          10.5,
                          weight: FontWeight.w600,
                          color: !available
                              ? _C.error
                              : (stock <= 3 ? _C.amber : _C.secondary),
                        ),
                      ),
                    ),
                    if (item['price_changed'] == true) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3E2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text('Price updated',
                            style: _sans(9,
                                weight: FontWeight.w700, color: _C.amber)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _money(available ? price * qty : price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _sans(15,
                            weight: FontWeight.w700,
                            color: available ? _C.primary : _C.outline,
                            letterSpacing: -0.2),
                      ),
                    ),
                    if (!available)
                      TextButton(
                        onPressed: busy ? null : () => _remove(item),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text('Remove',
                            style: _sans(11,
                                weight: FontWeight.w700, color: _C.error)),
                      )
                    else
                      _stepper(item, qty, stock, busy),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepper(
    Map<String, dynamic> item,
    int qty,
    int stock,
    bool busy,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: _C.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _C.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _qtyButton(
            Icons.remove_rounded,
            onTap: busy || qty <= 1 ? null : () => _changeQty(item, -1),
          ),
          SizedBox(
            width: 26,
            child: Text(
              '$qty',
              textAlign: TextAlign.center,
              style: _sans(12, weight: FontWeight.w700, color: _C.primary),
            ),
          ),
          _qtyButton(
            Icons.add_rounded,
            onTap: busy || (stock > 0 && qty >= stock)
                ? null
                : () => _changeQty(item, 1),
          ),
        ],
      ),
    );
  }

  Widget _qtyButton(IconData icon, {VoidCallback? onTap}) {
    return InkResponse(
      onTap: onTap,
      radius: 16,
      child: SizedBox(
        width: 26,
        height: 26,
        child: Icon(
          icon,
          size: 15,
          color: onTap == null ? _C.outlineVariant : _C.onSurfaceVariant,
        ),
      ),
    );
  }

  // ── Voucher ────────────────────────────────────────────────

  Widget _buildVoucherCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.forest.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_offer_outlined,
                  size: 18, color: _C.secondary),
              const SizedBox(width: 8),
              Text('Voucher',
                  style: _sans(12,
                      weight: FontWeight.w700, color: _C.primary)),
            ],
          ),
          const SizedBox(height: 10),
          if (_voucherCode != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$_voucherCode applied · −${_money(_voucherDiscount)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _sans(11.5,
                        weight: FontWeight.w700, color: _C.secondary),
                  ),
                ),
                TextButton(
                  onPressed: _clearVoucher,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text('Remove',
                      style: _sans(11,
                          weight: FontWeight.w700, color: _C.outline)),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _voucherCtrl,
                    textCapitalization: TextCapitalization.characters,
                    style: _sans(12, color: _C.primary),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Enter voucher code',
                      hintStyle: _sans(12, color: _C.outline),
                      filled: true,
                      fillColor: _C.containerLow,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _voucherBusy ? null : _applyVoucher,
                  style: FilledButton.styleFrom(
                    backgroundColor: _C.forest,
                    disabledBackgroundColor: _C.outlineVariant,
                    minimumSize: const Size(74, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _voucherBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text('Apply',
                          style: _sans(12,
                              weight: FontWeight.w700, color: Colors.white)),
                ),
              ],
            ),
          if (_voucherMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _voucherMessage!,
              style: _sans(10.5,
                  weight: FontWeight.w500,
                  color: _voucherOk ? _C.secondary : _C.error,
                  height: 1.35),
            ),
          ],
        ],
      ),
    );
  }

  // ── Order summary ──────────────────────────────────────────

  Widget _buildOrderSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _C.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.forest.withValues(alpha: 0.1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A173628),
            blurRadius: 16,
            spreadRadius: -2,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Order Summary', style: _serif(17)),
          const SizedBox(height: 12),
          _summaryRow(
            'Subtotal (${_selectedItems.length} '
            '${_selectedItems.length == 1 ? 'item' : 'items'})',
            _money(_subtotal),
          ),
          const SizedBox(height: 9),
          _summaryRow(
            'Shipping fee',
            _shipping == 0 ? 'FREE' : _money(_shipping),
            highlight: _shipping == 0,
          ),
          if (_discount > 0) ...[
            const SizedBox(height: 9),
            _summaryRow(
              'Voucher${_voucherCode != null ? ' (${_voucherCode!})' : ''}',
              '−${_money(_discount)}',
              highlight: true,
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: _C.containerHigh)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total',
                    style: _sans(15,
                        weight: FontWeight.w700, color: _C.primary)),
                Text(_money(_total),
                    style: _serif(21, weight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool highlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(label, style: _sans(13)),
        ),
        Text(
          value,
          style: highlight
              ? _sans(13, weight: FontWeight.w700, color: _C.secondary)
              : _sans(13, weight: FontWeight.w600, color: _C.primary),
        ),
      ],
    );
  }

  // ── Checkout bar ───────────────────────────────────────────

  Widget _buildCheckoutBar() {
    final enabled = _selectedItems.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: _C.surface.withValues(alpha: 0.97),
        border: Border(
          top: BorderSide(color: _C.outlineVariant.withValues(alpha: 0.25)),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F173628),
            blurRadius: 20,
            offset: Offset(0, -8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL ($_selectedQty '
                  '${_selectedQty == 1 ? 'ITEM' : 'ITEMS'})',
                  style: _sans(10,
                      weight: FontWeight.w500,
                      letterSpacing: 0.8,
                      color: _C.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(_money(_total),
                    style: _serif(19, weight: FontWeight.w700)),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 230),
                  child: FilledButton(
                    onPressed: enabled ? _openCheckout : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: _C.forest,
                      disabledBackgroundColor: _C.outlineVariant,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Proceed to Checkout',
                            maxLines: 1,
                            style: _sans(13.5,
                                weight: FontWeight.w600,
                                color: Colors.white),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_forward_rounded,
                              size: 17, color: Colors.white),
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
    );
  }
}
