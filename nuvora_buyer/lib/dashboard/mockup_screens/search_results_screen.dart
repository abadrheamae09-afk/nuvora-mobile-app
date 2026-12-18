// ============================================================
// search_results_screen.dart
// Live search mockup with results, recent searches, and
// empty / loading states.
// Design: "Botanical Boutique" (Playfair Display + Plus Jakarta Sans,
// forest-green / sage / amber palette).
// Routing and search logic are unchanged — only the visuals were updated.
// ============================================================

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/api/buyer_api.dart';
import '../../core/data/buyer_recent_searches.dart';
import '../../core/media/photo_search.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';
import 'mockup_widgets.dart';

// ── Design tokens (from the redesign) ───────────────────────
class _N {
  static const primary = Color(0xFF173628); // deep forest pine
  static const secondary = Color(0xFF44664B);
  static const secondaryContainer = Color(0xFFC2E9C7);
  static const onSecondaryContainer = Color(0xFF486A4F);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const surfaceContainer = Color(0xFFF0EDED);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const amber = Color(0xFFFABC4D);
  static const error = Color(0xFFBA1A1A);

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

const List<String> _trending = [
  'Sale items',
  'New arrivals',
  'Free shipping',
  'Electronics',
  'Fashion',
  'Beauty',
];

String _peso(num value) {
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

class MockupSearchResultsScreen extends StatefulWidget {
  const MockupSearchResultsScreen({super.key});

  @override
  State<MockupSearchResultsScreen> createState() =>
      _MockupSearchResultsScreenState();
}

class _MockupSearchResultsScreenState
    extends State<MockupSearchResultsScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _picker = ImagePicker();
  Timer? _searchDebounce;
  bool _searching = false;
  bool _hasResults = false;
  String? _searchError;

  /// Real catalogue rows from the same search the website's /search page runs.
  List<Map<String, dynamic>> _results = const [];
  List<Map<String, dynamic>> _stores = const [];

  /// 0 = products tab, 1 = stores tab.
  int _resultTab = 0;

  /// Terms searched on this device, newest first.
  List<String> _recentSearches = const [];

  // Search by photo. The temporary file is deleted as soon as ML Kit
  // has read it; only the in-memory bytes are kept for the preview.
  Uint8List? _photoBytes;
  String? _photoPath;
  bool _photoLoading = false;
  String? _photoError;
  List<String> _labels = const [];
  Set<String> _selectedLabels = <String>{};
  List<Map<String, dynamic>> _photoProducts = const [];

  // Design-only UI state
  final Set<int> _activeFilters = <int>{0};
  final Set<int> _wishlist = <int>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadRecentSearches());
    // Auto focus on open
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    // The term the buyer was looking at is worth keeping even when they
    // never pressed enter.
    final term = _ctrl.text.trim();
    if (term.length >= 2) unawaited(BuyerRecentSearches.add(term));

    _searchDebounce?.cancel();
    _deletePath(_photoPath);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _loadRecentSearches() async {
    final terms = await BuyerRecentSearches.all();
    if (!mounted) return;
    setState(() => _recentSearches = terms);
  }

  Future<void> _remember(String term) async {
    final terms = await BuyerRecentSearches.add(term);
    if (!mounted) return;
    setState(() => _recentSearches = terms);

    // Signed in, the same cleaning is stored on the server so the Home
    // Featured row can follow these searches. Guests stay on the phone.
    final clean = term.trim();
    if (clean.length >= 2) {
      try {
        await BuyerApi.instance.recordSearch(clean);
      } catch (_) {
        // Personalization is optional; searching still works.
      }
    }
  }

  /// "Clear search history": erases this buyer's own terms on the device and
  /// on the server. The Featured row then falls back to popular products.
  Future<void> _clearSearchHistory() async {
    await BuyerRecentSearches.clear();
    try {
      await BuyerApi.instance.clearSearchHistory();
    } catch (_) {
      // Clearing the device copy still resets the row for this session.
    }
    if (!mounted) return;
    setState(() => _recentSearches = const []);
  }

  /// Runs a search and records the term as a recent search.
  void _runSearch(String query) {
    _ctrl.text = query;
    _search(query);
    unawaited(_remember(query));
  }

  void _search(String q) {
    _searchDebounce?.cancel();

    if (_photoBytes != null) {
      _clearPhoto();
    }

    final term = q.trim();

    if (term.isEmpty) {
      setState(() {
        _searching = false;
        _hasResults = false;
        _searchError = null;
        _results = const [];
        _stores = const [];
      });
      return;
    }

    setState(() {
      _searching = true;
      _searchError = null;
    });

    _searchDebounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        // The same products and stores the website's search bar returns.
        final data = await BuyerApi.instance.search(term);
        if (!mounted) return;

        final products =
            (data['products'] as List?)?.cast<Map<String, dynamic>>() ??
                const <Map<String, dynamic>>[];
        final stores =
            (data['stores'] as List?)?.cast<Map<String, dynamic>>() ??
                const <Map<String, dynamic>>[];

        setState(() {
          _results = products;
          _stores = stores;
          _searching = false;
          _hasResults = true;
          _resultTab = products.isEmpty && stores.isNotEmpty ? 1 : 0;
        });
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _results = const [];
          _stores = const [];
          _searching = false;
          _hasResults = true;
          _searchError = error is BuyerApiException
              ? error.message
              : 'Could not search right now. Check your connection.';
        });
      }
    });
  }

  Future<void> _toggleWishlist(int productId) async {
    if (productId <= 0) return;
    try {
      final result = await BuyerApi.instance.toggleWishlist(productId);
      if (!mounted) return;
      setState(() {
        if (result['wishlisted'] == true) {
          _wishlist.add(productId);
        } else {
          _wishlist.remove(productId);
        }
      });
      await BuyerNavCounts.refresh();
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.statusCode == 401
              ? 'Please sign in to save items to your wishlist.'
              : error.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      // The heart simply stays as it was.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: const BuyerNavBar(),
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _N.primary,
        titleSpacing: 0,
        title: _buildSearchField(),
      ),
      body: _buildBody(),
    );
  }

  // ── Pill search field ───────────────────────────────────
  Widget _buildSearchField() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _N.surfaceLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _N.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 19, color: _N.secondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              onChanged: _search,
              onSubmitted: _runSearch,
              cursorColor: _N.primary,
              style: _sans(size: 14, color: _N.onSurface),
              decoration: InputDecoration.collapsed(
                hintText: 'Search products & stores...',
                hintStyle: _sans(size: 14, color: _N.outline),
              ),
            ),
          ),
          if (_ctrl.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _ctrl.clear();
                _search('');
              },
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, size: 17, color: _N.outline),
              ),
            ),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: const Color(0x99C1C8C2),
          ),
          IconButton(
            tooltip: 'Search by photo',
            onPressed: _openPhotoSheet,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(
              width: 48,
              height: 48,
            ),
            icon: const Icon(
              Icons.photo_camera_outlined,
              size: 19,
              color: _N.primary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Initial state: recent + trending ────────────────────
  Widget _buildInitialState() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, kBuyerNavBottomPadding),
      children: [
        if (_recentSearches.isNotEmpty) ...[
          Row(
            children: [
              Text('Recent Searches', style: _serif(size: 18, height: 1.3)),
              const Spacer(),
              TextButton(
                onPressed: _clearSearchHistory,
                style: TextButton.styleFrom(
                  foregroundColor: _N.secondary,
                  minimumSize: const Size(48, 48),
                ),
                child: Text(
                  'Clear search history',
                  style: _sans(
                    size: 12,
                    weight: FontWeight.w600,
                    color: _N.secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildRecentSearchesCard(),
          const SizedBox(height: 24),
        ],
        Row(
          children: [
            Text('Trending Now', style: _serif(size: 18, height: 1.3)),
            const SizedBox(width: 6),
            const Icon(Icons.local_fire_department,
                size: 18, color: _N.amber),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _trending.map(_tagChip).toList(),
        ),
      ],
    );
  }

  // ── The searches this buyer really made, newest first ──
  Widget _buildRecentSearchesCard() {
    return Container(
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
      child: Column(
        children: List.generate(_recentSearches.length, (i) {
          final term = _recentSearches[i];
          return Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _runSearch(term),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: _N.sageWash,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.history_rounded,
                            size: 17, color: _N.secondary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(term,
                            style: _sans(
                                size: 14,
                                weight: FontWeight.w500,
                                color: _N.primary)),
                      ),
                      const Icon(Icons.north_west_rounded,
                          size: 16, color: _N.outline),
                    ],
                  ),
                ),
              ),
              if (i < _recentSearches.length - 1)
                const Divider(
                    height: 1, indent: 58, color: _N.divider),
            ],
          );
        }),
      ),
    );
  }

  Widget _tagChip(String t) {
    return GestureDetector(
      onTap: () => _runSearch(t),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: _N.surfaceContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          t,
          style: _sans(
            size: 12,
            weight: FontWeight.w600,
            color: _N.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  // ── Body switch ─────────────────────────────────────────
  Widget _buildBody() {
    if (_photoBytes != null) return _buildPhotoBody();
    if (_searching) {
      return const Center(
        child: CircularProgressIndicator(color: _N.primary, strokeWidth: 2.5),
      );
    }
    if (_hasResults) return _buildResults();
    return _buildInitialState();
  }

  // ── Search by photo ─────────────────────────────────────
  Future<void> _openPhotoSheet() async {
    _focus.unfocus();

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _N.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _N.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Search by photo', style: _serif(size: 19)),
                const SizedBox(height: 4),
                Text(
                  'We read the photo on your phone and look for matching products. Nothing is uploaded.',
                  style: _sans(size: 12, color: _N.outline, height: 1.4),
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minLeadingWidth: 44,
                  leading: _sheetIcon(Icons.photo_camera_outlined),
                  title: Text('Take a photo',
                      style: _sans(size: 14, weight: FontWeight.w600)),
                  subtitle: Text('Use the camera now',
                      style: _sans(size: 11, color: _N.outline)),
                  onTap: () =>
                      Navigator.pop(sheetContext, ImageSource.camera),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minLeadingWidth: 44,
                  leading: _sheetIcon(Icons.photo_library_outlined),
                  title: Text('Choose from gallery',
                      style: _sans(size: 14, weight: FontWeight.w600)),
                  subtitle: Text('Pick a photo you already have',
                      style: _sans(size: 11, color: _N.outline)),
                  onTap: () =>
                      Navigator.pop(sheetContext, ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source != null && mounted) await _pickPhoto(source);
  }

  Widget _sheetIcon(IconData icon) {
    return Container(
      width: 44,
      height: 44,
      decoration: const BoxDecoration(
        color: _N.sageWash,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 22, color: _N.secondary),
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final oldPath = _photoPath;

    // The manifest declares CAMERA, so Android will not open the camera until
    // the buyer grants it. Ask here instead of sending them to Settings.
    if (source == ImageSource.camera) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (!mounted) return;
        if (status.isPermanentlyDenied) {
          await _showPermissionDialog();
        } else {
          _toast('Allow camera access to search with a photo.');
        }
        return;
      }
    }

    try {
      // Resize and compress before ML Kit touches the image.
      final shot = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 82,
      );
      if (shot == null) return;

      final bytes = await shot.readAsBytes();
      if (!mounted) {
        _deletePath(shot.path);
        return;
      }

      _deletePath(oldPath);
      setState(() {
        _photoBytes = bytes;
        _photoPath = shot.path;
        _photoLoading = false;
        _photoError = null;
        _photoProducts = const [];
        _labels = const [];
        _selectedLabels = <String>{};
        _searching = false;
        _hasResults = false;
      });

      // Straight to results: taking or choosing a photo should show similar
      // products without another tap.
      unawaited(_analysePhoto());
    } on PlatformException catch (error) {
      if (!mounted) return;
      if (_isPermissionError(error)) {
        await _showPermissionDialog();
      } else {
        _toast('Could not open the camera or gallery. Please try again.');
      }
    } catch (_) {
      _toast('Could not read that photo. Please try another one.');
    }
  }

  bool _isPermissionError(PlatformException error) {
    final code = error.code.toLowerCase();
    return code.contains('denied') ||
        code.contains('restricted') ||
        code.contains('permission');
  }

  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Camera and photos permission needed'),
        content: const Text(
          'Allow camera or photo access in Settings so Nuvora can search with a photo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              unawaited(openAppSettings());
            },
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }

  Future<void> _analysePhoto() async {
    final path = _photoPath;
    if (path == null || _photoBytes == null) return;

    setState(() {
      _photoLoading = true;
      _photoError = null;
    });

    try {
      final labels = await PhotoSearch.labelsForPath(path);
      if (!mounted) return;

      if (labels.isEmpty) {
        setState(() {
          _photoLoading = false;
          _photoError =
              'We could not recognise this photo. Try another one or search by name.';
        });
        return;
      }

      // One request with every label: the backend ranks the closest products
      // and reports which label matched each one.
      final data = await BuyerApi.instance.searchByPhotoLabels(labels);
      if (!mounted) return;

      final keywords =
          (data['keywords'] as List?)?.map((e) => e.toString()).toList() ??
              labels;
      final products =
          (data['products'] as List?)?.cast<Map<String, dynamic>>() ??
              const <Map<String, dynamic>>[];

      setState(() {
        _labels = keywords;
        _selectedLabels = keywords.toSet();
        _photoProducts = products;
        _photoLoading = false;
        _photoError = null;
      });
    } on BuyerApiException {
      if (!mounted) return;
      setState(() {
        _photoLoading = false;
        _photoError =
            'We could not look up similar products right now. Check your connection and try again.';
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _photoLoading = false;
        _photoError =
            'Search by photo is available in the Android and iOS app. Try searching by name on this device.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photoLoading = false;
        _photoError =
            'We could not recognise this photo. Try another one or search by name.';
      });
    } finally {
      _deletePath(path);
      if (mounted && _photoPath == path) {
        setState(() => _photoPath = null);
      }
    }
  }

  void _deletePath(String? path) {
    if (path == null || path.isEmpty) return;
    try {
      File(path).delete().catchError((Object _) => File(path));
    } catch (_) {
      // The OS may already have cleaned its cache; nothing to do.
    }
  }

  void _clearPhoto() {
    final path = _photoPath;
    _photoPath = null;
    _deletePath(path);
    if (!mounted) return;
    setState(() {
      _photoBytes = null;
      _photoLoading = false;
      _photoError = null;
      _labels = const [];
      _selectedLabels = <String>{};
      _photoProducts = const [];
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  List<Map<String, dynamic>> get _visiblePhotoProducts {
    if (_selectedLabels.isEmpty) return _photoProducts;
    return _photoProducts.where((product) {
      final matched = product['matched_keywords'];
      if (matched is List) {
        return matched.any((keyword) => _selectedLabels.contains('$keyword'));
      }
      final text = _productSearchText(product);
      return _selectedLabels.any(text.contains);
    }).toList();
  }

  String _productSearchText(Map<String, dynamic> product) {
    final category = product['category'] is Map
        ? (product['category'] as Map)['name']
        : product['category'];
    final store = product['store'] is Map
        ? (product['store'] as Map)['name']
        : '';
    return [product['name'], product['brand'], category, product['tags'], store]
        .map((value) => value?.toString().toLowerCase() ?? '')
        .join(' ');
  }

  Widget _buildPhotoBody() {
    final visible = _visiblePhotoProducts;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, kBuyerNavBottomPadding),
      children: [
        _buildPhotoHeader(visible.length),
        const SizedBox(height: 14),
        if (_photoLoading)
          _photoMessage(
            icon: null,
            title: 'Looking for similar products...',
            body: 'Matching your photo with products from our sellers.',
          )
        else if (_photoError != null)
          _photoMessage(
            icon: Icons.image_search_rounded,
            title: 'No matches this time',
            body: _photoError!,
            actions: [
              _photoAction('Try another photo', _openPhotoSheet),
              _textAction('Search by name', () {
                _clearPhoto();
                _focus.requestFocus();
              }),
            ],
          )
        else if (visible.isEmpty)
          _photoMessage(
            icon: Icons.search_off_rounded,
            title: 'No similar products found',
            body: 'Try another photo or search by name.',
            actions: [
              _textAction('Search by name', () {
                _clearPhoto();
                _focus.requestFocus();
              }),
              _photoAction('Try another photo', _openPhotoSheet),
            ],
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.60,
            ),
            itemBuilder: (_, i) {
              final product = visible[i];
              return _PhotoProductCard(
                product: product,
                onTap: () {
                  final id = buyerProductIdOf(product);
                  if (id > 0) {
                    openBuyerProduct(context, id, from: BuyerTab.home);
                  }
                },
              );
            },
          ),
      ],
    );
  }

  Widget _buildPhotoHeader(int count) {
    final status = _photoLoading
        ? 'Looking for similar products...'
        : '$count matching product${count == 1 ? '' : 's'}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(18),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: Image.memory(
                    _photoBytes!,
                    fit: BoxFit.cover,
                    semanticLabel: 'Photo used for this search',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Similar products', style: _serif(size: 18)),
                    const SizedBox(height: 3),
                    Text(status,
                        style: _sans(size: 11, color: _N.outline)),
                    if (_labels.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _labels
                            .map((label) => _keywordChip(label))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              TextButton.icon(
                onPressed: _openPhotoSheet,
                style: TextButton.styleFrom(foregroundColor: _N.primary),
                icon: const Icon(Icons.photo_camera_outlined, size: 16),
                label: const Text('Replace photo'),
              ),
              TextButton.icon(
                onPressed: _clearPhoto,
                style: TextButton.styleFrom(foregroundColor: _N.outline),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _keywordChip(String label) {
    final selected = _selectedLabels.contains(label);
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        if (selected) {
          _selectedLabels.remove(label);
        } else {
          _selectedLabels.add(label);
        }
      }),
      showCheckmark: false,
      backgroundColor: _N.surfaceLow,
      selectedColor: _N.primary,
      side: BorderSide(color: selected ? _N.primary : _N.border),
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      labelStyle: _sans(
        size: 11,
        weight: FontWeight.w600,
        color: selected ? Colors.white : _N.onSurfaceVariant,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }

  Widget _photoMessage({
    required IconData? icon,
    required String title,
    required String body,
    List<Widget> actions = const [],
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _N.border),
      ),
      child: Column(
        children: [
          if (icon == null)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: _N.primary,
              ),
            )
          else
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: _N.sageWash,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 26, color: _N.secondary),
            ),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center, style: _serif(size: 17)),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: _sans(size: 12, color: _N.outline, height: 1.45),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }

  Widget _photoAction(String label, VoidCallback onPressed) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _N.primary,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
      ),
      child: Text(label),
    );
  }

  Widget _textAction(String label, VoidCallback onPressed) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(foregroundColor: _N.primary),
      child: Text(label),
    );
  }

  // ── Results ─────────────────────────────────────────────
  Widget _buildResults() {
    if (_searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 44, color: _N.outline),
              const SizedBox(height: 12),
              Text('Could not search', style: _serif(size: 18)),
              const SizedBox(height: 6),
              Text(
                _searchError!,
                textAlign: TextAlign.center,
                style: _sans(size: 12, color: _N.outline, height: 1.5),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => _search(_ctrl.text),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty && _stores.isEmpty) {
      return const MEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        subtitle: 'Try different keywords or check your spelling.',
      );
    }

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _buildResultsHeader()),
        if (_stores.isNotEmpty)
          SliverToBoxAdapter(child: _buildResultTabs()),
        if (_resultTab == 0)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: _results.isEmpty
                ? SliverToBoxAdapter(
                    child: _tabEmpty('No products matched this search.'),
                  )
                : SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.62,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
                        final p = _results[i];
                        final id = buyerProductIdOf(p);
                        final price = (p['price'] as num?)?.toDouble() ?? 0;
                        final rating =
                            (p['rating'] as num?)?.toDouble() ?? 0;
                        final sold = (p['units_sold'] as num?)?.toInt() ?? 0;
                        return _ResultCard(
                          name: p['name']?.toString() ?? 'Product',
                          price: _peso(price),
                          imageUrl: p['image']?.toString(),
                          imageColor: _N.primary,
                          rating: rating,
                          sold: sold,
                          isWishlisted: _wishlist.contains(id),
                          onWishlist: () => _toggleWishlist(id),
                          onTap: () {
                            if (id > 0) {
                              openBuyerProduct(context, id,
                                  from: BuyerTab.home);
                            }
                          },
                        );
                      },
                      childCount: _results.length,
                    ),
                  ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _StoreResultCard(
                    store: _stores[i],
                    onTap: () {
                      final sellerId =
                          (_stores[i]['seller_id'] as num?)?.toInt() ?? 0;
                      if (sellerId > 0) openBuyerStore(context, sellerId);
                    },
                  ),
                ),
                childCount: _stores.length,
              ),
            ),
          ),
      ],
    );
  }

  Widget _tabEmpty(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: _sans(size: 13, color: _N.outline),
      ),
    );
  }

  // ── Products / Stores tabs (same split as the website) ──
  Widget _buildResultTabs() {
    final tabs = <(String, int, int)>[
      ('Products', _results.length, 0),
      ('Stores', _stores.length, 1),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Row(
        children: [
          for (final tab in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => _resultTab = tab.$3),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: _resultTab == tab.$3 ? _N.primary : _N.surfaceLow,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _resultTab == tab.$3 ? _N.primary : _N.border,
                    ),
                  ),
                  child: Text(
                    '${tab.$1} ${tab.$2}',
                    style: _sans(
                      size: 12,
                      weight: FontWeight.w600,
                      color: _resultTab == tab.$3
                          ? Colors.white
                          : _N.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildResultsHeader() {
    const filters = [
      ('Sort: Popularity', Icons.expand_more),
      ('Price: Low to High', null),
      ('Eco-Friendly', Icons.eco_outlined),
      ('Preferred', Icons.verified),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 0, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title + filters trigger
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Search Results',
                          style: _serif(size: 18, height: 1.3)),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          style: _sans(
                              size: 12, color: _N.onSurfaceVariant),
                          children: [
                            TextSpan(
                                text:
                                    '${_results.length + _stores.length} items found for '),
                            TextSpan(
                              text: '“${_ctrl.text}”',
                              style: _sans(
                                size: 12,
                                weight: FontWeight.w600,
                                color: _N.primary,
                              ).copyWith(fontStyle: FontStyle.italic),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _N.card,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x80C1C8C2)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0F173628),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.tune, size: 16, color: _N.primary),
                      const SizedBox(width: 6),
                      Text('Filters',
                          style: _sans(
                              size: 12,
                              weight: FontWeight.w600,
                              color: _N.primary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Filter chips strip
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              itemCount: filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _filterChip(
                i,
                filters[i].$1,
                filters[i].$2,
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Related searches
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.explore_outlined,
                        size: 14, color: _N.secondary),
                    const SizedBox(width: 6),
                    Text(
                      'RELATED SEARCHES',
                      style: _sans(
                        size: 10,
                        weight: FontWeight.w700,
                        color: _N.outline,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _trending.take(5).map(_tagChip).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }

  Widget _filterChip(int index, String label, IconData? icon) {
    final active = _activeFilters.contains(index);
    final isEco = index == 2;

    final Color bg;
    final Color fg;
    final Color borderColor;
    if (active && isEco) {
      bg = const Color(0x66C2E9C7);
      fg = _N.onSecondaryContainer;
      borderColor = const Color(0x3344664B);
    } else if (active) {
      bg = _N.primary;
      fg = Colors.white;
      borderColor = _N.primary;
    } else {
      bg = _N.surfaceLow;
      fg = _N.onSurfaceVariant;
      borderColor = const Color(0x4DC1C8C2);
    }

    return GestureDetector(
      onTap: () => setState(() {
        _activeFilters.contains(index)
            ? _activeFilters.remove(index)
            : _activeFilters.add(index);
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null && icon != Icons.expand_more) ...[
              Icon(
                icon,
                size: 14,
                color: index == 3 ? _N.amber : _N.secondary,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: _sans(
                size: 12,
                weight: FontWeight.w600,
                color: fg,
              ),
            ),
            if (icon == Icons.expand_more) ...[
              const SizedBox(width: 3),
              Icon(icon, size: 15, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Real catalogue card for photo results ───────────────────
class _PhotoProductCard extends StatelessWidget {
  const _PhotoProductCard({required this.product, required this.onTap});

  final Map<String, dynamic> product;
  final VoidCallback onTap;

  String get _name => (product['name'] ?? 'Product').toString();

  String get _store {
    final store = product['store'];
    if (store is Map) return (store['name'] ?? '').toString();
    return '';
  }

  num get _price => product['price'] is num ? product['price'] as num : 0;

  int get _stock =>
      (product['stock'] is num) ? (product['stock'] as num).toInt() : 0;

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

  int _soldOf() {
    final raw = product['sold_count'] ?? product['sold'];
    return raw is num ? raw.toInt() : 0;
  }

  String _soldShort() {
    final sold = _soldOf();
    if (sold <= 0) return '';
    if (sold >= 1000) {
      final k = sold / 1000;
      return '${k.toStringAsFixed(1)}k pcs sold';
    }
    return '$sold pcs sold';
  }

  @override
  Widget build(BuildContext context) {
    final inStock = _stock > 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: BuyerProductImage(
                  url: product['image'],
                  label: _name,
                  iconSize: 28,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                _name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _sans(
                  size: 12,
                  weight: FontWeight.w500,
                  color: _N.primary,
                  height: 1.3,
                ),
              ),
            ),
            if (_store.isNotEmpty) ...[
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  _store.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _sans(
                    size: 9,
                    weight: FontWeight.w700,
                    color: _N.secondary,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                _money(_price),
                style: _sans(
                  size: 15,
                  weight: FontWeight.w700,
                  color: _N.primary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 2, 2, 2),
              child: Text(
                inStock ? 'In stock ($_stock)' : 'Out of stock',
                style: _sans(
                  size: 10,
                  weight: FontWeight.w600,
                  color: inStock ? _N.secondary : _N.error,
                ),
              ),
            ),
            if (_soldOf() > 0) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 1, 2, 2),
                child: Text(
                  _soldShort(),
                  style: _sans(
                    size: 9,
                    color: _N.outline,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Result card (redesign) ──────────────────────────────────
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.name,
    required this.price,
    required this.imageUrl,
    required this.imageColor,
    required this.rating,
    required this.sold,
    required this.isWishlisted,
    required this.onWishlist,
    required this.onTap,
  });

  final String name;
  final String price;
  final String? imageUrl;
  final Color imageColor;
  final double rating;
  final int sold;
  final bool isWishlisted;
  final VoidCallback onWishlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image frame
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (imageUrl != null && imageUrl!.isNotEmpty)
                      BuyerProductImage(
                        url: imageUrl,
                        label: name,
                        iconSize: 30,
                        showProgress: false,
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(imageColor, Colors.white, 0.35)!,
                              imageColor,
                            ],
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.devices_other_rounded,
                              size: 44, color: Colors.white70),
                        ),
                      ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: GestureDetector(
                        onTap: onWishlist,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: Color(0xE6FFFFFF),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x1A000000),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: Icon(
                            isWishlisted
                                ? Icons.favorite
                                : Icons.favorite_border,
                            size: 16,
                            color: isWishlisted ? _N.error : _N.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _sans(
                  size: 13,
                  weight: FontWeight.w500,
                  color: _N.primary,
                  height: 1.3,
                ),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                children: [
                  const Icon(Icons.star_rounded, size: 14, color: _N.amber),
                  const SizedBox(width: 3),
                  Text(rating > 0 ? rating.toStringAsFixed(1) : 'New',
                      style: _sans(
                          size: 11,
                          weight: FontWeight.w600)),
                  if (sold > 0) ...[
                    const SizedBox(width: 4),
                    Text('· $sold sold',
                        style: _sans(size: 11, color: _N.outline)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
              child: Text(
                price,
                style: _sans(
                  size: 17,
                  weight: FontWeight.w700,
                  color: _N.primary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Store result card (the same store the website search lists) ──
class _StoreResultCard extends StatelessWidget {
  const _StoreResultCard({required this.store, required this.onTap});

  final Map<String, dynamic> store;
  final VoidCallback onTap;

  String get _name {
    final name = (store['name'] ?? '').toString().trim();
    return name.isEmpty ? 'NUVORA Store' : name;
  }

  int get _productCount => (store['product_count'] as num?)?.toInt() ?? 0;

  int get _followerCount => (store['follower_count'] as num?)?.toInt() ?? 0;

  bool get _verified => store['verified'] == true;

  String get _description => (store['description'] ?? '').toString().trim();

  String get _followers => _followerCount >= 1000
      ? '${(_followerCount / 1000).toStringAsFixed(1)}k'
      : '$_followerCount';

  @override
  Widget build(BuildContext context) {
    final initial = _name.substring(0, 1).toUpperCase();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: _N.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    initial,
                    style: _serif(size: 18, color: Colors.white),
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
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _serif(size: 16),
                            ),
                          ),
                          if (_verified) ...[
                            const SizedBox(width: 5),
                            const Icon(Icons.verified,
                                size: 15, color: _N.secondary),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$_followers followers · $_productCount products',
                        style: _sans(size: 11, color: _N.outline),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded,
                    size: 20, color: _N.outline),
              ],
            ),
            if (_description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                _description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _sans(size: 12, color: _N.onSurfaceVariant, height: 1.4),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _N.primary,
                  side: const BorderSide(color: _N.outlineVariant),
                  minimumSize: const Size.fromHeight(40),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.storefront_outlined, size: 16),
                label: const Text('Visit store'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
