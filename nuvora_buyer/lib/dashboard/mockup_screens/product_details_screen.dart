// ============================================================
// product_details_screen.dart
// Full product detail: image, price, description, stock,
// seller info, add to cart, buy now, add to wishlist.
//
// Restyled with the "Botanical Boutique" design (NUVORA):
// pine/sage palette, Playfair Display headlines, Plus Jakarta Sans
// body, pill buttons, soft cards, variation thumbnails and a
// variant / quantity bottom sheet.
//
// Routing is unchanged:
//   • SnackBar "View Cart"  -> MockupCartScreen
//   • Buy Now (confirmed)   -> MockupCartScreen
//   • Seller card / Visit   -> MockupSellerStoreScreen
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/media/buyer_images.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_add_to_cart_modal.dart';
import '../../core/widgets/buyer_product_image.dart';
import 'seller_store_screen.dart';
import 'cart_screen.dart';

// ------------------------------------------------------------
// Design tokens (from the redesign's DESIGN.md)
// If you use the google_fonts package, swap the font names in
// _headline()/_body() for GoogleFonts.playfairDisplay() and
// GoogleFonts.plusJakartaSans().
// ------------------------------------------------------------
class _T {
  // surfaces
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const containerLow = Color(0xFFF6F3F2);
  static const container = Color(0xFFF0EDED);
  static const containerHigh = Color(0xFFEAE7E7);

  // text
  static const primary = Color(0xFF012114);
  static const onSurfaceVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);

  // brand
  static const primaryContainer = Color(0xFF173628);
  static const primaryFixed = Color(0xFFC7EBD6);
  static const secondary = Color(0xFF44664B);
  static const secondaryContainer = Color(0xFFC2E9C7);
  static const tertiary = Color(0xFF281900);
  static const tertiaryFixedDim = Color(0xFFFABC4D);
  static const featuredBadge = Color(0xFFFDE8B3);

  // status
  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);

  static const shadow = Color(0x0F173628); // ~6% pine

  static const headlineFont = 'Playfair Display';
  static const bodyFont = 'Plus Jakarta Sans';
}

TextStyle _headline(double size, {FontWeight w = FontWeight.w600}) =>
    TextStyle(
      fontFamily: _T.headlineFont,
      fontSize: size,
      fontWeight: w,
      color: _T.primary,
      letterSpacing: -0.2,
      height: 1.25,
    );

TextStyle _body(double size,
        {FontWeight w = FontWeight.w400,
        Color color = _T.onSurfaceVariant,
        double? height,
        double letterSpacing = 0}) =>
    TextStyle(
      fontFamily: _T.bodyFont,
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

BoxDecoration _cardDecoration() => BoxDecoration(
      color: _T.card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _T.primary.withOpacity(0.05)),
      boxShadow: const [
        BoxShadow(
          color: _T.shadow,
          blurRadius: 16,
          spreadRadius: -2,
          offset: Offset(0, 4),
        ),
      ],
    );

String _peso(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '₱$b';
}

enum _SheetMode { select, cart, buy }

class MockupProductDetailsScreen extends StatefulWidget {
  const MockupProductDetailsScreen({
    super.key,
    this.productId,
    this.product,
    this.fromTab,
  });

  /// Database id of the product to load (`/api/products/{id}`).
  /// When provided and [product] is null, the screen loads the real
  /// product from the API (including the "You may also like" list).
  final int? productId;

  /// A product supplied by the caller (for example a cached route).
  /// When non-null it takes precedence over [productId].
  final Map<String, dynamic>? product;

  final BuyerTab? fromTab;

  @override
  State<MockupProductDetailsScreen> createState() =>
      _MockupProductDetailsScreenState();
}

class _MockupProductDetailsScreenState
    extends State<MockupProductDetailsScreen> {
  static const int _maxPerPurchase = 5;

  int _qty = 1;
  bool _inWishlist = false;
  int _imageIndex = 0;
  bool _addedToCart = false;
  bool _addingToCart = false;
  bool _buyingNow = false;

  // Real product loaded from the API (when [widget.productId] is set).
  Map<String, dynamic>? _product;
  List<Map<String, dynamic>> _vouchers = const [];
  List<Map<String, dynamic>> _related = const [];
  bool _loading = true;
  String? _error;

  final PageController _galleryCtrl = PageController();

  /// The seller's real photos, in the order the product page on the website
  /// shows them (`product.images`). Empty when the product has no photo;
  /// the gallery then renders the shared placeholder.
  List<_GalleryImage> _images = const [];

  /// Colour and size options plus the variant rows from the same API payload
  /// the website's product page reads (`colors`, `sizes`, `variants`).
  List<Map<String, dynamic>> _colorOptions = const [];
  List<String> _sizeOptions = const [];
  List<Map<String, dynamic>> _variantRows = const [];
  String? _selectedColor;
  String? _selectedSize;

  @override
  void dispose() {
    _galleryCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _currentVariant {
    for (final row in _variantRows) {
      final color = (row['color_name'] ?? '').toString();
      final size = (row['size'] ?? '').toString();
      final colorOk = _selectedColor == null || color == _selectedColor;
      final sizeOk = _selectedSize == null || size == _selectedSize;
      if (colorOk && sizeOk) return row;
    }
    return null;
  }

  /// The database id the cart and checkout endpoints need.
  int get _productId =>
      (widget.productId != null && widget.productId! > 0)
          ? widget.productId!
          : (_product?['id'] as num?)?.toInt() ?? 0;

  /// The variant row the buyer picked, as the backend's `variant_id`.
  int? get _variantId => (_currentVariant?['id'] as num?)?.toInt();

  int get _productPrice {
    final raw = _product?['price'];
    return raw is num ? raw.toInt() : 0;
  }

  int get _unitPrice {
    final raw = _currentVariant?['price'];
    return raw is num ? raw.toInt() : _productPrice;
  }

  int get _stock {
    final raw = _currentVariant?['stock'] ?? _product?['stock'];
    return raw is num ? raw.toInt() : 0;
  }

  int get _compareAtPrice {
    final raw = _product?['compare_at_price'];
    return raw is num ? raw.toInt() : 0;
  }

  double get _ratingAverage {
    final rating = _product?['rating'];
    final raw = rating is Map ? rating['average'] : null;
    return raw is num ? raw.toDouble() : 0;
  }

  int get _reviewCount {
    final raw = _product?['review_count'];
    return raw is num ? raw.toInt() : 0;
  }

  int get _soldCount {
    final raw = _product?['sold_count'];
    return raw is num ? raw.toInt() : 0;
  }

  Map<String, dynamic>? get _store {
    final store = _product?['store'];
    return store is Map ? Map<String, dynamic>.from(store) : null;
  }

  String get _storeName =>
      (_store?['name'] ?? 'NUVORA Store').toString();

  int get _storeId {
    final raw = _store?['id'];
    return raw is num ? raw.toInt() : 0;
  }

  bool get _storeVerified => _store?['verified'] == true;

  Color? get _selectedColorSwatch {
    for (final option in _colorOptions) {
      if ((option['name'] ?? '').toString() == _selectedColor) {
        return _hexColor(option['hex']?.toString());
      }
    }
    return null;
  }

  String get _categoryLabel {
    final category = _product?['category'];
    final name = category is Map ? (category['name'] ?? '').toString() : '';
    return name.trim().isEmpty ? 'NUVORA' : name.trim().toUpperCase();
  }

  int get _maxQty => _stock < _maxPerPurchase ? _stock : _maxPerPurchase;

  String get _summary {
    final parts = <String>[
      if (_selectedColor != null) _selectedColor!,
      if (_selectedSize != null && _sizeOptions.length > 1) _selectedSize!,
    ];
    return parts.isEmpty ? 'Default' : parts.join(', ');
  }

  @override
  void initState() {
    super.initState();

    // Use a pre-supplied product when available (for example a cached
    // route); otherwise load the real product from the API.
    if (widget.product != null) {
      final product = Map<String, dynamic>.from(widget.product!);
      final recommended = product['recommended'];
      if (recommended is List) {
        _related = [
          for (final row in recommended)
            if (row is Map) Map<String, dynamic>.from(row),
        ];
      }
      _applyProduct(product);
      _loading = false;
    } else if (widget.productId != null && widget.productId! > 0) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);

    try {
      final data = await BuyerApi.instance.productDetail(widget.productId!);
      final product = Map<String, dynamic>.from(data['product'] as Map);

      final recommended = data['recommended'];
      if (recommended is List) {
        _related = [
          for (final row in recommended)
            if (row is Map) Map<String, dynamic>.from(row),
        ];
      } else {
        _related = const [];
      }

      final store = product['store'] is Map
          ? Map<String, dynamic>.from(product['store'] as Map)
          : <String, dynamic>{};
      final storeId = (store['id'] as num?)?.toInt() ?? 0;

      var vouchers = <Map<String, dynamic>>[];
      if (storeId > 0) {
        try {
          final vouchersData = await BuyerApi.instance.storeVouchers(storeId);
          vouchers = vouchersData.map((v) => Map<String, dynamic>.from(v)).toList();
        } catch (_) {
          // Vouchers are non-critical; keep the product page usable.
        }
      }

      if (!mounted) return;
      setState(() {
        _applyProduct(product);
        _vouchers = vouchers;
        _loading = false;
        _error = null;
        _inWishlist = false;
        _qty = 1;
      });
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.statusCode == 404
            ? 'This product is no longer available.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load this product. Check your connection.';
      });
    }
  }

  /// Reads the same fields the buyer website's product page reads. The
  /// gallery never invents a photo: when the product has none, [_images] stays
  /// empty and [BuyerProductImage] draws its placeholder.
  void _applyProduct(Map<String, dynamic> product) {
    _product = product;
    _images = _galleryImagesOf(product);
    _imageIndex = 0;

    final colors = product['colors'];
    _colorOptions = [
      for (final row in (colors is List ? colors : const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];

    final sizes = product['sizes'];
    _sizeOptions = [
      for (final row in (sizes is List ? sizes : const []))
        if (row.toString().trim().isNotEmpty) row.toString().trim(),
    ];

    final variants = product['variants'];
    _variantRows = [
      for (final row in (variants is List ? variants : const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];

    _selectedColor = _colorOptions.isEmpty
        ? null
        : (_colorOptions.first['name'] ?? '').toString();
    _selectedSize = _sizeOptions.isEmpty ? null : _sizeOptions.first;

    // A reload can arrive while the gallery is already scrolled (for
    // example after a retry); start that new photo list from the first one.
    if (_galleryCtrl.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _galleryCtrl.hasClients) _galleryCtrl.jumpToPage(0);
      });
    }
  }

  /// Every photo this product really has, read through the one shared URL
  /// builder the other buyer screens use ([BuyerImages]).
  ///
  /// [BuyerImages.galleryOf] accepts the API's list shape (and a JSON string
  /// or plain list of paths), resolves relative paths and old hosts, and
  /// deduplicates. The product's own `image` is the cover fallback, exactly
  /// like the website's cards.
  List<_GalleryImage> _galleryImagesOf(Map<String, dynamic> product) {
    final images = [
      for (final image in BuyerImages.galleryOf(product))
        _GalleryImage(
          url: image.url,
          thumbUrl: image.thumbUrl,
          color: image.color,
        ),
    ];

    if (images.isEmpty) {
      final cover = BuyerImages.forProduct(product);
      if (cover != null) {
        images.add(_GalleryImage(url: cover, thumbUrl: '', color: ''));
      }
    }

    return images;
  }

  void _selectColor(String name) {
    if (_selectedColor == name) return;
    setState(() {
      _selectedColor = name;
      if (_qty > _maxQty) _qty = _maxQty;
    });

    // Same behaviour as the website: a colour-tagged photo jumps the gallery.
    final index = _images.indexWhere(
      (image) => image.color.toLowerCase() == name.toLowerCase(),
    );
    if (index >= 0) _galleryGoTo(index);
  }

  void _selectSize(String size) {
    setState(() {
      _selectedSize = size;
      if (_qty > _maxQty) _qty = _maxQty;
    });
  }

  void _galleryGoTo(int index) {
    if (!_galleryCtrl.hasClients || _images.isEmpty) return;
    final target = index.clamp(0, _images.length - 1);
    _galleryCtrl.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onGalleryPage(int index) {
    setState(() => _imageIndex = index);

    // Swiping onto a colour-tagged photo selects that colour, like the site.
    final color = _images[index].color;
    if (color.isEmpty || _selectedColor == color) return;
    final hasOption = _colorOptions.any(
      (option) => (option['name'] ?? '').toString().toLowerCase() == color.toLowerCase(),
    );
    if (!hasOption) return;
    final match = _colorOptions.firstWhere(
      (option) => (option['name'] ?? '').toString().toLowerCase() == color.toLowerCase(),
    );
    _selectColor((match['name'] ?? color).toString());
  }

  void _openImageViewer() {
    if (_images.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ProductImageViewer(
          images: [for (final image in _images) BuyerImages.resolve(image.url)],
          initialIndex: _imageIndex,
          label: (_product?['name'] ?? 'Product').toString(),
        ),
      ),
    );
  }

  /// Plain in-app message. Errors are always red and are never the success
  /// modal, so a failed add can only ever show the failure.
  void _notify(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 90),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          backgroundColor: error ? _T.error : _T.primaryContainer,
          content: Row(
            children: [
              Icon(
                error
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: _body(13, w: FontWeight.w600, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
  }

  /// The real add: POST /api/buyer/cart with the product, the selected
  /// variant and the quantity. The success modal is shown only after the
  /// server confirms the line was saved.
  Future<void> _addToCart() async {
    if (_addingToCart) return;

    final productId = _productId;
    if (productId <= 0) {
      _notify('This product could not be identified. Please reload it.',
          error: true);
      return;
    }
    if (_stock <= 0) {
      _notify('This item is out of stock.', error: true);
      return;
    }
    if (_variantRows.isNotEmpty && _variantId == null) {
      _notify('Choose an available colour and size first.', error: true);
      return;
    }

    setState(() => _addingToCart = true);

    try {
      final result = await BuyerApi.instance.addToCart(
        productId,
        variantId: _variantId,
        qty: _qty,
      );

      if (!mounted) return;
      setState(() {
        _addingToCart = false;
        _addedToCart = true;
      });

      unawaited(BuyerNavCounts.refresh());

      await BuyerAddToCartModal.show(
        context,
        productName: (_product?['name'] ?? 'Product').toString(),
        cartCount: (result['cart_count'] as num?)?.toInt(),
        onViewCart: _openCart,
      );
    } on BuyerApiException catch (error) {
      _notify(error.message, error: true);
    } catch (_) {
      _notify('Could not add this item to your cart. Please try again.',
          error: true);
    } finally {
      if (mounted) setState(() => _addingToCart = false);
    }
  }

  void _openCart() {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MockupCartScreen()),
    );
  }

  /// Buy Now: the backend prices this one product (GET /api/buyer/buy-now)
  /// and checkout is opened with that single line only — never the cart's
  /// other products.
  Future<void> _buyNow() async {
    if (_buyingNow) return;

    final productId = _productId;
    if (productId <= 0) {
      _notify('This product could not be identified. Please reload it.',
          error: true);
      return;
    }
    if (!await BuyerApi.instance.hasSession()) {
      _notify('Please sign in to check out.', error: true);
      return;
    }

    setState(() => _buyingNow = true);

    try {
      final data = await BuyerApi.instance.buyNowCheckout(
        productId: productId,
        variantId: _variantId,
        qty: _qty,
      );

      final rows = data['items'];
      final items = [
        for (final row in (rows is List ? rows : const []))
          if (row is Map) Map<String, dynamic>.from(row),
      ];

      if (!mounted) return;
      if (items.isEmpty) {
        _notify('Could not start checkout for this item.', error: true);
        return;
      }

      await Navigator.of(context).push(buyerCheckoutRoute(items: items));
    } on BuyerApiException catch (error) {
      _notify(error.message, error: true);
    } catch (_) {
      _notify('Could not start checkout. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _buyingNow = false);
    }
  }

  // ----------------------------------------------------------
  // VARIANT / QUANTITY BOTTOM SHEET
  // ----------------------------------------------------------
  void _openVariantSheet(_SheetMode mode) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void update(VoidCallback fn) {
            setState(fn);
            setSheet(() {});
          }

          return _buildSheet(ctx, mode, update);
        },
      ),
    );
  }

  Widget _buildSheet(
      BuildContext sheetCtx, _SheetMode mode, void Function(VoidCallback) update) {
    final total = _unitPrice * _qty;
    final confirmLabel = switch (mode) {
      _SheetMode.cart => 'Confirm Add to Cart (${_peso(total)})',
      _SheetMode.buy => 'Confirm Buy Now (${_peso(total)})',
      _SheetMode.select => 'Confirm Selection',
    };

    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      Color? dot,
    }) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? _T.primaryFixed.withOpacity(0.2) : _T.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? _T.primary
                  : _T.outlineVariant.withOpacity(0.6),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot != null) ...[
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: dot,
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: _T.outlineVariant.withOpacity(0.6)),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: _body(12,
                    w: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? _T.primary : _T.onSurfaceVariant,
                    letterSpacing: 0.2),
              ),
            ],
          ),
        ),
      );
    }

    Widget sectionTitle(String left, String right) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(left.toUpperCase(),
                style: _body(11,
                    w: FontWeight.w700,
                    color: _T.primary,
                    letterSpacing: 1.0)),
            Text(right,
                style: _body(12, w: FontWeight.w600, color: _T.secondary)),
          ],
        );

    final divider = Divider(
        height: 1, color: _T.outlineVariant.withOpacity(0.3), thickness: 1);

    return Container(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetCtx).size.height * 0.85),
      decoration: const BoxDecoration(
        color: _T.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 40,
            offset: Offset(0, -12),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _T.outlineVariant.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // header: thumb, price, stock, close
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: _T.containerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _T.primary.withOpacity(0.1)),
                    ),
                    child: BuyerProductImage(
                      url: _images.isEmpty ? null : _images[_imageIndex].url,
                      label: (_product?['name'] ?? 'Product').toString(),
                      iconSize: 30,
                      backgroundColor: _T.containerLow,
                      placeholderColor: _T.outlineVariant,
                      cacheWidth: 160,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(_peso(_unitPrice),
                                style: _body(22,
                                    w: FontWeight.w700,
                                    color: _T.primary,
                                    letterSpacing: -0.3)),
                            if (_compareAtPrice > _unitPrice) ...[
                              const SizedBox(width: 8),
                              Text(_peso(_compareAtPrice),
                                  style: _body(12, color: _T.outline).copyWith(
                                      decoration: TextDecoration.lineThrough)),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                  color: _T.secondary,
                                  shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Text('Stock: $_stock pieces',
                                style: _body(12,
                                    w: FontWeight.w500,
                                    color: _T.secondary)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text.rich(
                          TextSpan(
                            text: 'Selected: ',
                            style: _body(11, w: FontWeight.w500),
                            children: [
                              TextSpan(
                                text: _summary,
                                style: _body(11,
                                    w: FontWeight.w700, color: _T.primary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(sheetCtx).pop(),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                          color: _T.container, shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded,
                          size: 18, color: _T.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              divider,
              // Real colour options from the product's variants.
              if (_colorOptions.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      sectionTitle('Colour', _selectedColor ?? ''),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _colorOptions.map((option) {
                          final name = (option['name'] ?? 'Default').toString();
                          return chip(
                            label: name,
                            dot: _hexColor(option['hex']?.toString()),
                            selected: _selectedColor == name,
                            onTap: () {
                              update(() {
                                _selectedColor = name;
                                if (_qty > _maxQty) _qty = _maxQty;
                              });
                              final index = _images.indexWhere((image) =>
                                  image.color.toLowerCase() ==
                                  name.toLowerCase());
                              if (index >= 0) _galleryGoTo(index);
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                divider,
              ],
              // Size options, only when the seller defined more than one.
              if (_sizeOptions.length > 1) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      sectionTitle('Size', _selectedSize ?? ''),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _sizeOptions
                            .map((size) => chip(
                                  label: size,
                                  selected: _selectedSize == size,
                                  onTap: () => update(() {
                                    _selectedSize = size;
                                    if (_qty > _maxQty) _qty = _maxQty;
                                  }),
                                ))
                            .toList(),
                      ),
                    ],
                  ),
                ),
                divider,
              ],
              // quantity
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('QUANTITY',
                            style: _body(11,
                                w: FontWeight.w700,
                                color: _T.primary,
                                letterSpacing: 1.0)),
                        const SizedBox(height: 2),
                        Text('Max per purchase: $_maxPerPurchase',
                            style: _body(11, color: _T.outline)),
                      ],
                    ),
                    _qtyStepper(
                      onMinus: () => update(() {
                        if (_qty > 1) _qty--;
                      }),
                      onPlus: () => update(() {
                        if (_qty < _maxQty) _qty++;
                      }),
                    ),
                  ],
                ),
              ),
              // confirm
              GestureDetector(
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  switch (mode) {
                    case _SheetMode.cart:
                      unawaited(_addToCart());
                      break;
                    case _SheetMode.buy:
                      unawaited(_buyNow());
                      break;
                    case _SheetMode.select:
                      break;
                  }
                },
                child: Container(
                  width: double.infinity,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _T.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40173628),
                        blurRadius: 16,
                        spreadRadius: -2,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(confirmLabel,
                      style: _body(14,
                          w: FontWeight.w600,
                          color: Colors.white,
                          letterSpacing: 0.2)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // BUILD
  // ----------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: _T.surface,
        bottomNavigationBar: const BuyerNavBar(),
        body: Center(
          child: CircularProgressIndicator(color: _T.secondary),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        backgroundColor: _T.surface,
        bottomNavigationBar: const BuyerNavBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline,
                    size: 40, color: _T.error),
                const SizedBox(height: 12),
                Text(_error!,
                    textAlign: TextAlign.center,
                    style: _body(14, color: _T.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      bottomNavigationBar: const BuyerNavBar(),
      backgroundColor: _T.surface,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // ── Top bar ─────────────────────────────────
              SliverAppBar(
                pinned: true,
                backgroundColor: _T.surface,
                surfaceTintColor: Colors.transparent,
                foregroundColor: _T.primary,
                elevation: 0,
                scrolledUnderElevation: 0,
                centerTitle: true,
                shadowColor: _T.shadow,
                title: Text(
                  (_product?['store'] is Map
                          ? (_product?['store']['name'] ?? 'NUVORA Store')
                              .toString()
                              .toUpperCase()
                          : 'TECHZONE PH'),
                  style: _body(11,
                      w: FontWeight.w600,
                      letterSpacing: 1.4,
                      color: _T.onSurfaceVariant),
                ),
                actions: [
                  _circleAction(
                    icon: _inWishlist
                        ? Icons.favorite_rounded
                        : Icons.favorite_outline_rounded,
                    color: _inWishlist ? _T.error : _T.primary,
                    onPressed: () =>
                        setState(() => _inWishlist = !_inWishlist),
                  ),
                  _circleAction(
                    icon: Icons.share_outlined,
                    onPressed: () {},
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              // ── Image gallery (square) ──────────────────
              SliverToBoxAdapter(child: _buildGallery()),
              // ── Variation thumbnails ────────────────────
              SliverToBoxAdapter(child: _buildVariantStrip()),
              // ── Details ──────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category
                      Text(
                        _categoryLabel,
                        style: _body(11,
                            w: FontWeight.w700,
                            color: _T.secondary,
                            letterSpacing: 1.2),
                      ),
                      const SizedBox(height: 12),
                      // Product name
                      Text(
                        (_product?['name']?.toString() ??
                            'Wireless Earbuds Pro – Active Noise Cancellation, 30-hr Battery'),
                        style: _headline(24),
                      ),
                      const SizedBox(height: 14),
                      // Rating + See All
                      _buildRatingRow(),
                      const SizedBox(height: 16),
                      // Pricing bar
                      _buildPriceBar(),
                      const SizedBox(height: 16),
                      // Seller card
                      _buildSellerCard(),
                      const SizedBox(height: 16),
                      // Variations entry row
                      _buildVariationRow(),
                      const SizedBox(height: 16),
                      // Shipping snippet
                      _buildShippingSnippet(),
                      const SizedBox(height: 22),
                      // Description
                      Container(
                        padding: const EdgeInsets.only(top: 18),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                                color: _T.outlineVariant.withOpacity(0.3)),
                          ),
                        ),
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Description', style: _headline(18)),
                            const SizedBox(height: 10),
                            Text(
                              ((_product?['description'] ?? '')
                                      .toString()
                                      .trim()
                                      .isEmpty)
                                  ? 'No description has been added for this product yet.'
                                  : (_product!['description'])
                                      .toString()
                                      .trim(),
                              style: _body(14, height: 1.6),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                      // Reviews
                      Text('Reviews', style: _headline(18)),
                      const SizedBox(height: 12),
                      _buildReviewSnippet(),
                      // "You may also like" (after Reviews)
                      if (_related.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        Text('You may also like',
                            style: _headline(18)),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 168,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _related.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, i) =>
                                _relatedProductCard(_related[i]),
                          ),
                        ),
                      ],
                      // Bottom CTA padding
                      const SizedBox(height: 110),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // ── Fixed bottom CTA ────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                color: _T.surface.withOpacity(0.97),
                border: Border(
                  top: BorderSide(color: _T.primary.withOpacity(0.05)),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14173628),
                    blurRadius: 24,
                    offset: Offset(0, -8),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    // Wishlist (round icon button)
                    GestureDetector(
                      onTap: () =>
                          setState(() => _inWishlist = !_inWishlist),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: _T.card,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: _T.outlineVariant.withOpacity(0.4)),
                          boxShadow: const [
                            BoxShadow(
                              color: _T.shadow,
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          _inWishlist
                              ? Icons.favorite_rounded
                              : Icons.favorite_outline_rounded,
                          size: 22,
                          color: _inWishlist ? _T.error : _T.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Add to cart (ghost pill) -> opens sheet
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: _addingToCart
                            ? 'Adding to cart'
                            : 'Add to Cart',
                        child: GestureDetector(
                          onTap: _addingToCart
                              ? null
                              : () => _openVariantSheet(_SheetMode.cart),
                          child: Container(
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F6F4),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: _T.primaryContainer),
                            ),
                            child: _addingToCart
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _T.primaryContainer,
                                    ),
                                  )
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _addedToCart
                                            ? Icons.check_rounded
                                            : Icons.shopping_bag_outlined,
                                        size: 18,
                                        color: _T.primaryContainer,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _addedToCart
                                              ? 'Added ✓'
                                              : 'Add to Cart',
                                          overflow: TextOverflow.ellipsis,
                                          style: _body(14,
                                              w: FontWeight.w600,
                                              color: _T.primaryContainer,
                                              letterSpacing: 0.2),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Buy now (primary pill) -> opens sheet
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: _buyingNow ? 'Opening checkout' : 'Buy Now',
                        child: GestureDetector(
                          onTap: _buyingNow
                              ? null
                              : () => _openVariantSheet(_SheetMode.buy),
                          child: Container(
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _T.primaryContainer,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x40173628),
                                  blurRadius: 16,
                                  spreadRadius: -2,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: _buyingNow
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    'Buy Now',
                                    style: _body(14,
                                        w: FontWeight.w600,
                                        color: Colors.white,
                                        letterSpacing: 0.2),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // TOP BAR
  // ----------------------------------------------------------
  Widget _circleAction({
    required IconData icon,
    required VoidCallback onPressed,
    Color color = _T.primary,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Center(
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _T.card.withOpacity(0.8),
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: _T.shadow,
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Icon(icon, size: 20, color: color),
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // GALLERY
  // ----------------------------------------------------------
  Widget _buildGallery() {
    final count = _images.length;
    final name = (_product?['name'] ?? 'Product').toString();
    final featured = _product?['featured'] == true;

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Square stage. `contain` keeps the whole product visible, the
              // same way the website's product photo is never cropped.
              ColoredBox(
                color: _T.containerLow,
                child: count == 0
                    ? BuyerProductImage(
                        url: null,
                        label: name,
                        iconSize: 96,
                        backgroundColor: _T.containerLow,
                        placeholderColor: _T.outlineVariant,
                        showProgress: false,
                      )
                    : PageView.builder(
                        controller: _galleryCtrl,
                        itemCount: count,
                        onPageChanged: _onGalleryPage,
                        itemBuilder: (context, index) => GestureDetector(
                          onTap: _openImageViewer,
                          child: BuyerProductImage(
                            url: _images[index].url,
                            label: name,
                            fit: BoxFit.contain,
                            iconSize: 64,
                            backgroundColor: _T.containerLow,
                            placeholderColor: _T.outlineVariant,
                            cacheWidth: 1200,
                          ),
                        ),
                      ),
              ),
              if (featured)
                Positioned(
                  top: 16,
                  left: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _T.featuredBadge,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [
                        BoxShadow(
                          color: _T.shadow,
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      'FEATURED',
                      style: _body(11,
                          w: FontWeight.w700,
                          color: _T.tertiary,
                          letterSpacing: 0.9),
                    ),
                  ),
                ),
              if (count > 1)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 3),
                        decoration: BoxDecoration(
                          color: _T.primary.withOpacity(0.75),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_imageIndex + 1} / $count',
                          style: _body(11,
                              w: FontWeight.w600,
                              color: _T.surface,
                              letterSpacing: 0.6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(count, (i) {
                          final active = _imageIndex == i;
                          return GestureDetector(
                            onTap: () => _galleryGoTo(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              width: active ? 9 : 6,
                              height: active ? 9 : 6,
                              decoration: BoxDecoration(
                                color: active
                                    ? _T.primary
                                    : Colors.white.withOpacity(0.75),
                                shape: BoxShape.circle,
                                border: active
                                    ? Border.all(
                                        color: Colors.white, width: 2)
                                    : null,
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        // Real thumbnails, using the server's small derivative when it exists.
        if (count > 1)
          Container(
            height: 70,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: count,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = i == _imageIndex;
                final image = _images[i];
                return GestureDetector(
                  onTap: () => _galleryGoTo(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 56,
                    height: 56,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: _T.card,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: selected
                            ? _T.primary
                            : _T.outlineVariant.withOpacity(0.5),
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: BuyerProductImage(
                        url: image.thumbUrl.isEmpty
                            ? image.url
                            : image.thumbUrl,
                        label: '$name photo ${i + 1}',
                        iconSize: 18,
                        backgroundColor: _T.containerLow,
                        placeholderColor: _T.outlineVariant,
                        showProgress: false,
                        cacheWidth: 160,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // ----------------------------------------------------------
  // VARIATION THUMBNAIL STRIP
  // ----------------------------------------------------------
  Widget _buildVariantStrip() {
    if (_colorOptions.isEmpty && _sizeOptions.length <= 1) {
      return const SizedBox.shrink();
    }

    final total = _colorOptions.isNotEmpty
        ? _colorOptions.length
        : _sizeOptions.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: _T.outlineVariant.withOpacity(0.2)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$total ${total == 1 ? 'OPTION' : 'OPTIONS'} AVAILABLE',
                style: _body(12,
                    w: FontWeight.w700,
                    color: _T.primary,
                    letterSpacing: 0.8),
              ),
              Row(
                children: [
                  Text('Tap to view',
                      style: _body(11, w: FontWeight.w500)),
                  const Icon(Icons.chevron_right_rounded,
                      size: 14, color: _T.onSurfaceVariant),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (_colorOptions.isNotEmpty)
                  for (final option in _colorOptions)
                    _variantChip(
                      label: (option['name'] ?? 'Default').toString(),
                      selected: (option['name'] ?? '').toString() ==
                          _selectedColor,
                      swatch: _hexColor(option['hex']?.toString()),
                      onTap: () => _selectColor(
                          (option['name'] ?? 'Default').toString()),
                    )
                else
                  for (final size in _sizeOptions)
                    _variantChip(
                      label: size,
                      selected: size == _selectedSize,
                      onTap: () => _selectSize(size),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _variantChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color? swatch,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: selected
                ? _T.primary.withOpacity(0.05)
                : _T.containerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? _T.primary
                  : _T.outlineVariant.withOpacity(0.4),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: swatch ?? _T.card,
                  borderRadius: BorderRadius.circular(6),
                  border:
                      Border.all(color: _T.outlineVariant.withOpacity(0.3)),
                ),
                alignment: Alignment.center,
                child: swatch == null
                    ? Icon(Icons.straighten_rounded,
                        size: 22, color: _T.primaryContainer)
                    : null,
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 64),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _body(10,
                      w: selected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          selected ? _T.primary : _T.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _hexColor(String? hex) {
    var value = (hex ?? '').replaceAll('#', '').trim();
    if (value.length == 3) {
      value = value.split('').map((c) => '$c$c').join();
    }
    if (value.length == 6) value = 'FF$value';
    final parsed = int.tryParse(value, radix: 16);
    return parsed == null ? _T.containerHigh : Color(parsed);
  }

  // ----------------------------------------------------------
  // INFO BLOCKS
  // ----------------------------------------------------------
  Widget _buildRatingRow() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _T.containerLow.withOpacity(0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _T.outlineVariant.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(5, (i) {
                    final full = _ratingAverage >= i + 1;
                    final half = !full && _ratingAverage > i;
                    return Icon(
                      full
                          ? Icons.star_rounded
                          : half
                              ? Icons.star_half_rounded
                              : Icons.star_outline_rounded,
                      size: 18,
                      color: _T.tertiaryFixedDim,
                    );
                  }),
                ),
                Text(
                    _reviewCount == 0
                        ? 'No reviews yet'
                        : _ratingAverage.toStringAsFixed(1),
                    style: _body(12, w: FontWeight.w700, color: _T.primary)),
                if (_soldCount > 0) ...[
                  Text('•', style: _body(12, color: _T.outline)),
                  Text('$_soldCount sold',
                      style: _body(12,
                          w: FontWeight.w500, color: _T.secondary)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
            decoration: BoxDecoration(
              color: _T.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _T.primary.withOpacity(0.1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('See All ($_reviewCount)',
                    style: _body(11,
                        w: FontWeight.w700,
                        color: _T.primary,
                        letterSpacing: 0.3)),
                const Icon(Icons.chevron_right_rounded,
                    size: 14, color: _T.primary),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(_peso(_unitPrice),
                    style: _body(26,
                        w: FontWeight.w700,
                        color: _T.primary,
                        letterSpacing: -0.3)),
                if (_compareAtPrice > _unitPrice) ...[
                  const SizedBox(width: 10),
                  Text(
                    _peso(_compareAtPrice),
                    style: _body(14, color: _T.outline).copyWith(
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_compareAtPrice > _unitPrice)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _T.errorContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${(((_compareAtPrice - _unitPrice) / _compareAtPrice) * 100).round()}% OFF',
                style: _body(11,
                    w: FontWeight.w700,
                    color: _T.onErrorContainer,
                    letterSpacing: 0.8),
              ),
            ),
        ],
      ),
    );
  }

  // Variations entry row -> opens the bottom sheet
  Widget _buildVariationRow() {
    if (_colorOptions.isEmpty && _sizeOptions.length <= 1) {
      return const SizedBox.shrink();
    }

    return GestureDetector(
      onTap: () => _openVariantSheet(_SheetMode.select),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _T.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _T.primary.withOpacity(0.1)),
          boxShadow: const [
            BoxShadow(
              color: _T.shadow,
              blurRadius: 12,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Text('VARIATIONS',
                style: _body(11,
                    w: FontWeight.w600,
                    color: _T.onSurfaceVariant,
                    letterSpacing: 0.8)),
            const SizedBox(width: 12),
            if (_selectedColorSwatch != null) ...[
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _selectedColorSwatch,
                  shape: BoxShape.circle,
                  border: Border.all(color: _T.primary.withOpacity(0.2)),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                _summary,
                overflow: TextOverflow.ellipsis,
                style: _body(12, w: FontWeight.w700, color: _T.primary),
              ),
            ),
            Text('Choose', style: _body(12, color: _T.outline)),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: _T.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _qtyStepper(
      {required VoidCallback onMinus, required VoidCallback onPlus}) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _T.containerLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _T.outlineVariant.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _qtyButton(Icons.remove_rounded, onMinus),
          SizedBox(
            width: 40,
            child: Text(
              '$_qty',
              textAlign: TextAlign.center,
              style: _body(14, w: FontWeight.w700, color: _T.primary),
            ),
          ),
          _qtyButton(Icons.add_rounded, onPlus),
        ],
      ),
    );
  }

  Widget _qtyButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: _T.card,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: _T.shadow,
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Icon(icon, size: 16, color: _T.primary),
      ),
    );
  }

  Widget _buildShippingSnippet() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _T.containerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _T.outlineVariant.withOpacity(0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: _T.card,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _T.shadow,
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: const Icon(Icons.local_shipping_outlined,
                size: 18, color: _T.secondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Free standard shipping',
                    style: _body(12, w: FontWeight.w700, color: _T.primary)),
                const SizedBox(height: 2),
                Text('Estimated delivery within 2–4 business days.',
                    style: _body(12, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // SELLER
  // ----------------------------------------------------------
  Widget _buildSellerCard() {
    void openStore() => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MockupSellerStoreScreen(
              sellerId: _storeId > 0 ? _storeId : null,
              storeName: _storeName,
              fromTab: widget.fromTab,
            ),
          ),
        );

    return GestureDetector(
      onTap: openStore,
      child: Container(
        decoration: _cardDecoration(),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _T.secondaryContainer.withOpacity(0.6),
                shape: BoxShape.circle,
                border: Border.all(color: _T.primary.withOpacity(0.1)),
              ),
              child: Center(
                child: Text(
                  (_store?['initials'] ?? 'NS').toString(),
                  style: _body(14,
                      w: FontWeight.w700, color: _T.primaryContainer),
                ),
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
                        child: Text(_storeName,
                            overflow: TextOverflow.ellipsis,
                            style: _body(13,
                                w: FontWeight.w700, color: _T.primary)),
                      ),
                      if (_storeVerified) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.verified_rounded,
                            size: 16, color: _T.secondary),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined,
                          size: 14, color: _T.tertiaryFixedDim),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          (((_store?['city'] ?? '') as String? ?? '').trim()
                                  .isEmpty)
                              ? 'Ships from the Philippines'
                              : (_store!['city'] as String).trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _body(12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: openStore,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _T.primaryContainer),
                ),
                child: Text('Visit Shop',
                    style: _body(11,
                        w: FontWeight.w700,
                        color: _T.primaryContainer,
                        letterSpacing: 0.4)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // REVIEWS
  // ----------------------------------------------------------
  Widget _buildReviewSnippet() {
    const reviews = [
      {
        'name': 'Maria S.',
        'rating': 5,
        'comment': 'Amazing sound quality! The noise cancellation works great.',
        'date': '2 days ago',
      },
      {
        'name': 'Carlo T.',
        'rating': 4,
        'comment': 'Great earbuds, comfortable fit. Battery life is excellent.',
        'date': '5 days ago',
      },
    ];

    return Column(
      children: reviews.map((r) {
        final rating = r['rating'] as int;
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: _T.card.withOpacity(0.85),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _T.outlineVariant.withOpacity(0.4)),
            boxShadow: const [
              BoxShadow(
                color: _T.shadow,
                blurRadius: 16,
                spreadRadius: -2,
                offset: Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: _T.secondaryContainer.withOpacity(0.7),
                    child: Text(
                      (r['name'] as String)[0],
                      style: _body(14,
                          w: FontWeight.w700, color: _T.primaryContainer),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r['name'] as String,
                            style: _body(13,
                                w: FontWeight.w700, color: _T.primary)),
                        const SizedBox(height: 2),
                        Row(
                          children: List.generate(
                            5,
                            (i) => Icon(
                              i < rating
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 14,
                              color: i < rating
                                  ? _T.tertiaryFixedDim
                                  : _T.outlineVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(r['date'] as String,
                      style: _body(12, color: _T.outline)),
                ],
              ),
              const SizedBox(height: 10),
              Text(r['comment'] as String, style: _body(14, height: 1.5)),
            ],
          ),
        );
      }).toList(),
    );
  }

  void _openRelated(Map<String, dynamic> product) {
    final id = buyerProductIdOf(product);
    if (id <= 0) return;
    openBuyerProduct(context, id, from: widget.fromTab);
  }

  Widget _relatedProductCard(Map<String, dynamic> product) {
    final name = product['name']?.toString() ?? 'Product';
    final image = product['image']?.toString() ?? '';
    final price = product['price'];
    final oldPrice = product['old_price'];
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    final sold = _soldOf(product);
    final storeName = (product['store'] is Map
            ? (product['store'] as Map)['name']?.toString().trim() ?? ''
            : null) ??
        'NUVORA Store';
    final discount = (product['discount_percent'] as num?)?.toInt() ?? 0;

    return GestureDetector(
      onTap: () => _openRelated(product),
      child: Container(
        width: 150,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _T.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _T.primary.withValues(alpha: 0.06)),
          boxShadow: const [
            BoxShadow(
              color: _T.shadow,
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      color: _T.containerLow,
                      child: BuyerProductImage(
                        url: image,
                        label: name,
                        iconSize: 36,
                        backgroundColor: _T.containerLow,
                        placeholderColor: _T.outlineVariant,
                      ),
                    ),
                  ),
                  if (stock <= 0)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _T.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'SOLD OUT',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (discount > 0)
                    Positioned(
                      top: 0,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 4),
                        decoration: const BoxDecoration(
                          color: Color(0xFFFDE8B3),
                          borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(4)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$discount%',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: _T.primary,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              'OFF',
                              style: TextStyle(
                                fontSize: 7,
                                fontWeight: FontWeight.w800,
                                color: _T.primary,
                                height: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          storeName.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: _T.secondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: Text(
                                price is num ? _peso(price.toInt()) : '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  color: _T.secondary,
                                ),
                              ),
                            ),
                            if (oldPrice is num &&
                                price is num &&
                                oldPrice > price) ...
                              [
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    _peso(oldPrice.toInt()),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: _T.outline,
                                    ).copyWith(
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ),
                              ],
                          ],
                        ),
                        if (sold > 0) ...
                          [
                            const SizedBox(height: 2),
                            Text(
                              _soldShort(sold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                color: _T.outline,
                                height: 1.1,
                              ),
                            ),
                          ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
}

/// One photo of the product, with the small derivative the server may have
/// generated and the colour the seller tagged it with (if any).
class _GalleryImage {
  const _GalleryImage({
    required this.url,
    required this.thumbUrl,
    required this.color,
  });

  final String url;
  final String thumbUrl;
  final String color;
}

/// Full-screen viewer: swipe between the same photos, pinch (or double-tap)
/// to zoom, and the platform back gesture closes it.
class _ProductImageViewer extends StatefulWidget {
  const _ProductImageViewer({
    required this.images,
    required this.initialIndex,
    required this.label,
  });

  final List<String?> images;
  final int initialIndex;
  final String label;

  @override
  State<_ProductImageViewer> createState() => _ProductImageViewerState();
}

class _ProductImageViewerState extends State<_ProductImageViewer> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.images.length - 1);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.images.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) => InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: BuyerProductImage(
                  url: widget.images[index],
                  label: '${widget.label} photo ${index + 1}',
                  fit: BoxFit.contain,
                  iconSize: 64,
                  backgroundColor: Colors.black,
                  placeholderColor: Colors.white38,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Close',
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_index + 1} / ${widget.images.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}