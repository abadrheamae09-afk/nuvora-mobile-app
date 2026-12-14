// ============================================================
// checkout_screen.dart
// Checkout for the lines the buyer selected in the cart. The items,
// prices and quantities are the backend cart's (passed in by the cart
// screen); the shipping fee and voucher discount use the same values
// the website's checkout page uses.
//
// Placing the order uses the website's POST /orders with the saved
// delivery address and the logistics partner the buyer picked.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/api/buyer_api.dart';
import '../../core/widgets/buyer_product_image.dart';
import 'add_edit_address_screen.dart';
import 'address_select_screen.dart';

// ── Design tokens (from the redesign) ───────────────────────
class _N {
  static const primary = Color(0xFF173628); // deep forest pine
  static const primaryDeep = Color(0xFF012114);
  static const secondary = Color(0xFF44664B);
  static const secondaryContainer = Color(0xFFC2E9C7);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const surfaceContainerHigh = Color(0xFFEAE7E7);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);

  static const border = Color(0x4DC1C8C2); // outline-variant @ 30%
  static const divider = Color(0x33C1C8C2); // outline-variant @ 20%
  static const shadow = Color(0x0A173628); // rgba(23,54,40,.04)

  // Register these families in pubspec.yaml (or swap for google_fonts).
  // If they are not registered, Flutter falls back to the default font.
  static const serifFamily = 'PlayfairDisplay';
  static const sansFamily = 'PlusJakartaSans';
}

TextStyle _serif({
  double size = 18,
  FontWeight weight = FontWeight.w600,
  Color color = _N.primary,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: _N.serifFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

TextStyle _sans({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _N.onSurface,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: _N.sansFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

const List<Map<String, dynamic>> _paymentMethods = [
  {
    'id': 'cod',
    'label': 'Cash on Delivery',
    'sub': 'Pay upon parcel receipt',
    'icon': Icons.payments_outlined,
  },
  {
    'id': 'gcash',
    'label': 'GCash',
    'sub': 'Pay with your e-wallet',
    'icon': Icons.account_balance_wallet_outlined,
  },
  {
    'id': 'maya',
    'label': 'Maya',
    'sub': 'Pay with your Maya wallet',
    'icon': Icons.account_balance_wallet_outlined,
  },
];

class MockupCheckoutScreen extends StatefulWidget {
  const MockupCheckoutScreen({
    super.key,
    this.items = const [],
    this.voucherCode,
    this.voucherDiscount = 0,
  });

  /// The selected cart lines, in the backend cart's own shape.
  final List<Map<String, dynamic>> items;

  final String? voucherCode;
  final double voucherDiscount;

  @override
  State<MockupCheckoutScreen> createState() => _MockupCheckoutScreenState();
}

class _MockupCheckoutScreenState extends State<MockupCheckoutScreen> {
  String _paymentId = 'cod';
  bool _busy = false;

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _addresses = const [];
  List<Map<String, dynamic>> _shippingOptions = const [];
  int? _addressId;
  String? _logisticId;

  @override
  void initState() {
    super.initState();
    _loadCheckout();
  }

  /// The website's checkout data: saved addresses and the server's own
  /// merchandise total (never a number guessed on the device).
  Future<void> _loadCheckout() async {
    try {
      final data = await BuyerApi.instance.checkout();
      if (!mounted) return;

      final rows = data['addresses'];
      final addresses = [
        for (final row in (rows is List ? rows : const []))
          if (row is Map) Map<String, dynamic>.from(row),
      ];

      final shippingRows = data['shipping_options'];
      final options = [
        for (final row in (shippingRows is List ? shippingRows : const []))
          if (row is Map) Map<String, dynamic>.from(row),
      ];

      setState(() {
        _addresses = addresses;
        _shippingOptions = options;

        // Keep the buyer's own choice when it still exists; otherwise fall
        // back to the server's default address.
        final currentId = _addressId;
        final stillThere = addresses.any(
            (address) => (address['id'] as num?)?.toInt() == currentId);
        _addressId = stillThere
            ? currentId
            : (data['default_address_id'] as num?)?.toInt() ??
                (addresses.isEmpty
                    ? null
                    : (addresses.first['id'] as num?)?.toInt());

        // The logistics partners come from the backend, not from this screen.
        if (options.isNotEmpty &&
            !options.any((option) => option['id']?.toString() == _logisticId)) {
          _logisticId = options.first['id']?.toString();
        } else if (options.isEmpty) {
          _logisticId = null;
        }

        _loading = false;
        _error = null;
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load your checkout. Check your connection.';
      });
    }
  }

  Map<String, dynamic>? get _selectedAddress {
    for (final address in _addresses) {
      if ((address['id'] as num?)?.toInt() == _addressId) return address;
    }
    return _addresses.isEmpty ? null : _addresses.first;
  }

  String _addressLine(Map<String, dynamic> address) => [
        address['street'],
        address['barangay'],
        address['municipality'],
        address['province'],
        address['postal_code'],
      ]
          .map((value) => (value ?? '').toString().trim())
          .where((value) => value.isNotEmpty)
          .join(', ');

  /// The cart lines were priced by the backend; the server re-prices every
  /// line again when the order is placed.
  double get _merchTotal => _itemsTotal;

  /// The delivery fee of the chosen logistics partner, returned by
  /// GET /api/buyer/checkout. Null while no partner is known, so the screen
  /// never invents a fee for the buyer.
  double? get _shippingFee {
    for (final option in _shippingOptions) {
      if (option['id']?.toString() == _logisticId) {
        return (option['fee'] as num?)?.toDouble() ?? 0;
      }
    }
    return null;
  }

  double get _shippingTotal => _shippingFee ?? 0;

  int _qtyOf(Map<String, dynamic> item) =>
      (item['qty'] as num?)?.toInt() ?? 1;

  double _priceOf(Map<String, dynamic> item) =>
      (item['price'] as num?)?.toDouble() ?? 0;

  double get _itemsTotal => widget.items.fold(
        0,
        (sum, item) => sum + _priceOf(item) * _qtyOf(item),
      );

  /// Never more than the merchandise total, exactly like the website.
  double get _discount {
    final discount = widget.voucherDiscount;
    if (discount <= 0) return 0;
    return discount > _merchTotal ? _merchTotal : discount;
  }

  double get _grandTotal {
    final total = _merchTotal + _shippingTotal - _discount;
    return total < 0 ? 0 : total;
  }

  // Group lines by the seller name the cart returned.
  Map<String, List<Map<String, dynamic>>> get _bySeller {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final item in widget.items) {
      final seller = (item['seller_name'] ?? 'NUVORA Store').toString();
      map.putIfAbsent(seller, () => []).add(item);
    }
    return map;
  }

  /// Opens the buyer's saved addresses and uses the one they pick.
  Future<void> _pickAddress() async {
    final selected = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => const MockupAddressSelectScreen(selectable: true),
      ),
    );

    if (!mounted || selected == null) return;

    setState(() {
      _addressId = (selected['id'] as num?)?.toInt();
      final index = _addresses.indexWhere(
          (address) => (address['id'] as num?)?.toInt() == _addressId);
      if (index >= 0) _addresses[index] = selected;
    });
  }

  Future<void> _placeOrder() async {
    if (_busy) return;

    final address = _selectedAddress;
    if (address == null) {
      final add = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Add a delivery address',
              style: _sans(
                  size: 16, weight: FontWeight.w700, color: _N.primary)),
          content: Text(
            'Every order needs a delivery address. Add one now and it is '
            'saved to your Nuvora account. Your cart is kept.',
            style: _sans(size: 13, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Add address'),
            ),
          ],
        ),
      );

      if (add == true && mounted) {
        await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => const MockupAddEditAddressScreen(),
          ),
        );
        if (mounted) await _loadCheckout();
      }
      return;
    }

    final logisticId = int.tryParse(_logisticId ?? '');
    if (logisticId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a logistics partner to deliver this order.')),
      );
      return;
    }

    setState(() => _busy = true);

    try {
      // The website's own checkout: stock, shipping fee, voucher and the
      // order number all come from the backend, not from this screen.
      final result = await BuyerApi.instance.placeOrder({
        'full_name': address['full_name'],
        'mobile': address['mobile'],
        'street': address['street'],
        'barangay': address['barangay'],
        'municipality': address['municipality'],
        'province': address['province'],
        'postal_code': address['postal_code'],
        'delivery_type': 'standard',
        'logistic_id': logisticId,
        'payment_method': _paymentId,
        if (widget.voucherCode != null) 'voucher_code': widget.voucherCode,
        'items': [
          for (final item in widget.items)
            {
              'id': (item['product_id'] as num?)?.toInt() ?? 0,
              if (item['variant_id'] != null) 'variant_id': item['variant_id'],
              'name': item['name'],
              'price': _priceOf(item),
              'qty': _qtyOf(item),
              'image': item['image'],
              'color': item['color'],
              'size': item['size'],
              'sku': item['sku'],
            },
        ],
      });

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Order placed',
              style: _sans(
                  size: 16, weight: FontWeight.w700, color: _N.primary)),
          content: Text(
            'Your order ${result['order_number']} is confirmed. You can '
            'follow it in My Orders.',
            style: _sans(size: 13, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not place this order. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return Scaffold(
        bottomNavigationBar: const BuyerNavBar(),
        backgroundColor: _N.surface,
        appBar: AppBar(
          backgroundColor: _N.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: _N.primary,
          centerTitle: true,
          title: Text('Checkout', style: _serif(size: 20, height: 1.3)),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.shopping_cart_outlined,
                    size: 42, color: _N.outline),
                const SizedBox(height: 12),
                Text('Nothing to check out',
                    style: _serif(size: 18)),
                const SizedBox(height: 6),
                Text(
                  'Select at least one item in your cart first.',
                  textAlign: TextAlign.center,
                  style: _sans(size: 12, color: _N.outline),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      bottomNavigationBar: const BuyerNavBar(),
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _N.primary,
        centerTitle: true,
        title: Text('Checkout', style: _serif(size: 20, height: 1.3)),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Icon(Icons.verified_user_outlined,
                size: 22, color: _N.secondary),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                // ── Delivery address ─────────────────────
                _buildAddressCard(),
                const SizedBox(height: 14),
                _buildShippingSelector(),
                // ── Items per seller ─────────────────────
                ..._bySeller.entries
                    .map((e) => _buildSellerBlock(e.key, e.value)),
                // ── Payment method ───────────────────────
                _buildPaymentSelector(),
                const SizedBox(height: 14),
                // ── Order summary ────────────────────────
                _buildSummaryCard(),
                const SizedBox(height: 16),
                _buildTrustRow(),
              ],
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  // ── Shared pieces ───────────────────────────────────────
  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _N.border),
        boxShadow: const [
          BoxShadow(
            color: _N.shadow,
            blurRadius: 16,
            spreadRadius: -2,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _cardTitle(String title, IconData icon, {String? trailing}) {
    return Row(
      children: [
        Icon(icon, size: 20, color: _N.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title,
              style: _sans(
                  size: 14, weight: FontWeight.w700, color: _N.primary)),
        ),
        if (trailing != null)
          Text(trailing,
              style: _sans(
                  size: 11,
                  weight: FontWeight.w600,
                  color: _N.secondary)),
      ],
    );
  }

  // ── Delivery address ────────────────────────────────────
  Widget _buildAddressCard() {
    final address = _selectedAddress;

    return GestureDetector(
      onTap: _loading ? null : _pickAddress,
      child: _card(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0x99C2E9C7),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_on,
                  size: 20, color: _N.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Delivery address',
                            style: _sans(
                                size: 14,
                                weight: FontWeight.w700,
                                color: _N.primary)),
                      ),
                      Text(
                        address == null ? 'Add' : 'Change',
                        style: _sans(
                            size: 11,
                            weight: FontWeight.w700,
                            color: _N.secondary),
                      ),
                      const Icon(Icons.chevron_right,
                          size: 16, color: _N.secondary),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (_loading)
                    Text('Loading your saved addresses...',
                        style: _sans(size: 12, height: 1.5))
                  else if (_error != null)
                    Text(_error!, style: _sans(size: 12, height: 1.5))
                  else if (address == null)
                    Text(
                      'No saved address yet. Tap here to add your delivery '
                      'address.',
                      style: _sans(size: 12, height: 1.5),
                    )
                  else ...[
                    Text(
                      '${address['full_name']} • ${address['mobile']}',
                      style: _sans(
                          size: 12, weight: FontWeight.w600, height: 1.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _addressLine(address),
                      style: _sans(size: 12, height: 1.5),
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

  // ── Logistics partner ───────────────────────────────────
  Widget _buildShippingSelector() {
    if (_shippingOptions.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardTitle('Logistics Partner', Icons.local_shipping_outlined),
            const SizedBox(height: 12),
            for (int i = 0; i < _shippingOptions.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _shippingOption(_shippingOptions[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _shippingOption(Map<String, dynamic> option) {
    final id = option['id']?.toString() ?? '';
    final selected = _logisticId == id;
    final fee = (option['fee'] as num?)?.toDouble() ?? 0;

    return GestureDetector(
      onTap: () => setState(() => _logisticId = id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? _N.sageWash : _N.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? _N.primary : _N.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              size: 18,
              color: _N.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                option['label']?.toString() ?? id,
                style: _sans(
                  size: 13,
                  weight: FontWeight.w600,
                  color: _N.primary,
                ),
              ),
            ),
            Text(_money(fee),
                style: _sans(size: 13, weight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  // ── Seller block ────────────────────────────────────────
  Widget _buildSellerBlock(
    String seller,
    List<Map<String, dynamic>> lines,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Seller header
            Container(
              padding: const EdgeInsets.only(bottom: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _N.divider)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.storefront,
                      size: 20, color: _N.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(seller,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _serif(size: 17, height: 1.3)),
                  ),
                  Text('${lines.length} ${lines.length == 1 ? 'item' : 'items'}',
                      style: _sans(
                          size: 11,
                          weight: FontWeight.w600,
                          color: _N.outline)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Lines
            for (int i = 0; i < lines.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, color: _N.divider),
                ),
              _buildLine(lines[i]),
            ],
            const SizedBox(height: 14),
            // Seller note
            TextField(
              style: _sans(size: 12),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: _N.surfaceLow,
                hintText: 'Leave a note for the seller...',
                hintStyle: _sans(size: 12, color: _N.outline),
                prefixIcon: const Icon(Icons.mode_comment_outlined,
                    size: 18, color: _N.outline),
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _N.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: _N.primary, width: 1),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Delivery is charged once for the whole order (see Payment
            // Summary), so the seller block never invents a second fee.
            Row(
              children: [
                const Icon(Icons.local_shipping_outlined,
                    size: 16, color: _N.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Delivery fee is shown in the Payment Summary.',
                      style: _sans(
                          size: 11.5, color: _N.onSurfaceVariant)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLine(Map<String, dynamic> item) {
    final qty = _qtyOf(item);
    final price = _priceOf(item);
    final variant = [
      item['color'],
      item['size'],
    ].where((value) => (value ?? '').toString().trim().isNotEmpty).join(' · ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: _N.surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _N.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: BuyerProductImage(
            url: item['image'],
            label: (item['name'] ?? '').toString(),
            iconSize: 24,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (item['name'] ?? 'Product').toString(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _sans(
                  size: 14,
                  weight: FontWeight.w600,
                  color: _N.primary,
                  height: 1.3,
                ),
              ),
              if (variant.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(variant,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _sans(size: 11, color: _N.outline)),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    _money(price * qty),
                    style: _sans(
                      size: 16,
                      weight: FontWeight.w700,
                      color: _N.primary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _N.surfaceLow,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('Qty: $qty',
                        style: _sans(
                            size: 12,
                            weight: FontWeight.w600,
                            color: _N.onSurfaceVariant)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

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

  // ── Payment method ──────────────────────────────────────
  Widget _buildPaymentSelector() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle('Payment Method', Icons.account_balance_wallet,
              trailing: 'Instant Verification'),
          const SizedBox(height: 12),
          for (int i = 0; i < _paymentMethods.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _paymentOption(_paymentMethods[i]),
          ],
        ],
      ),
    );
  }

  Widget _paymentOption(Map<String, dynamic> method) {
    final id = method['id'] as String;
    final selected = _paymentId == id;

    return GestureDetector(
      onTap: () => setState(() => _paymentId = id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? _N.sageWash : _N.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? _N.primary : _N.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 30,
              decoration: BoxDecoration(
                color: _N.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(method['icon'] as IconData,
                  size: 18, color: _N.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    method['label'] as String,
                    style: _sans(
                      size: 14,
                      weight: FontWeight.w600,
                      color: selected ? _N.primary : _N.onSurface,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(method['sub'] as String,
                      style: _sans(size: 12, color: _N.outline)),
                ],
              ),
            ),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? _N.primary : Colors.transparent,
                border: Border.all(
                  color: selected ? _N.primary : _N.outlineVariant,
                  width: 2,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 12, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  // ── Summary ─────────────────────────────────────────────
  Widget _buildSummaryCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payment Summary',
              style: _sans(
                  size: 14, weight: FontWeight.w700, color: _N.primary)),
          const SizedBox(height: 12),
          _row('Merchandise Total', _money(_merchTotal)),
          const SizedBox(height: 10),
          _row(
            'Total Shipping Fee',
            _shippingFee == null
                ? 'Choose a logistics partner'
                : (_shippingTotal == 0
                    ? 'FREE'
                    : _money(_shippingTotal)),
          ),
          if (_discount > 0) ...[
            const SizedBox(height: 10),
            _row(
              'Voucher${widget.voucherCode != null ? ' (${widget.voucherCode})' : ''}',
              '−${_money(_discount)}',
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _N.divider)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text('Order Total',
                      style: _sans(
                          size: 14,
                          weight: FontWeight.w700,
                          color: _N.primary)),
                ),
                Text(
                  _money(_grandTotal),
                  style: _serif(
                      size: 22, weight: FontWeight.w700, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: _sans(size: 13, color: _N.onSurfaceVariant)),
        Text(value,
            style: _sans(size: 13, weight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildTrustRow() {
    Widget item(IconData icon, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: _N.secondary),
            const SizedBox(width: 6),
            Text(text, style: _sans(size: 12, color: _N.outline)),
          ],
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        item(Icons.lock_outline, 'Secure checkout'),
        const SizedBox(width: 24),
        item(Icons.verified_user_outlined, 'Buyer protection'),
      ],
    );
  }

  // ── Bottom bar ──────────────────────────────────────────
  Widget _buildBottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xF2FCF9F8),
        boxShadow: [
          BoxShadow(
            color: Color(0x14173628),
            blurRadius: 24,
            spreadRadius: -4,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Total Payment:',
                      style: _sans(
                          size: 12, color: _N.onSurfaceVariant)),
                  Text(
                    _money(_grandTotal),
                    style: _serif(
                        size: 20, weight: FontWeight.w700, height: 1.3),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : _placeOrder,
                  style: FilledButton.styleFrom(
                    backgroundColor: _N.primary,
                    disabledBackgroundColor: _N.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: const StadiumBorder(),
                    elevation: 3,
                    shadowColor: const Color(0x40173628),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Place Order',
                                style: _sans(
                                    size: 14,
                                    weight: FontWeight.w600,
                                    color: Colors.white)),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward, size: 18),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}