// ============================================================
// address_select_screen.dart
// The buyer's real saved delivery addresses.
//
// Reads the same `user_addresses` rows the website's profile and
// checkout pages read (GET/POST/PUT/DELETE /api/buyer/addresses,
// with the website's own BuyerController validation). Add, edit,
// delete and "set as default" all go through those rules.
//
// When opened from checkout it is selectable: tapping a card marks
// it and "Use Selected Address" returns that address to checkout.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import 'add_edit_address_screen.dart';

// ------------------------------------------------------------
// Design tokens for this screen (Botanical Boutique design
// system). Private so nothing else in the app is affected.
// ------------------------------------------------------------
class _T {
  // Surfaces
  static const background = Color(0xFFFCF9F8);
  static const surfaceLowest = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const surfaceContainer = Color(0xFFF0EDED);

  // Text / outline
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);

  // Brand
  static const primary = Color(0xFF012114);
  static const primaryContainer = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const secondaryFixed = Color(0xFFC5ECCA);
  static const onSecondaryFixedVariant = Color(0xFF2C4E35);

  // Status
  static const error = Color(0xFFBA1A1A);

  // Shadows
  static const shadow = Color(0x0A173628); // 4%

  // Fonts (add Playfair Display + Plus Jakarta Sans to the project)
  static const serif = 'Playfair Display';
  static const sans = 'Plus Jakarta Sans';

  static const headlineSm = TextStyle(
    fontFamily: serif,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    color: primary,
  );
  static const bodyMd = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 20 / 14,
    color: onSurface,
  );
  static const bodySm = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 18 / 12,
    color: onSurfaceVariant,
  );
  static const labelLg = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.14,
  );
  static const labelMd = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.24,
  );
  static const labelSm = TextStyle(
    fontFamily: sans,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.4,
  );
}

class MockupAddressSelectScreen extends StatefulWidget {
  const MockupAddressSelectScreen({super.key, this.selectable = false});

  /// True from checkout: tapping a card selects it and the bottom button
  /// returns that address. False from the profile: the screen manages the
  /// saved list instead.
  final bool selectable;

  @override
  State<MockupAddressSelectScreen> createState() =>
      _MockupAddressSelectScreenState();
}

class _MockupAddressSelectScreenState extends State<MockupAddressSelectScreen> {
  List<Map<String, dynamic>> _addresses = const [];
  bool _loading = true;
  String? _error;
  int? _selectedId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final addresses = await BuyerApi.instance.addresses();
      if (!mounted) return;

      final defaultId = addresses
          .firstWhere(
            (address) => address['is_default'] == true,
            orElse: () => const <String, dynamic>{},
          )['id']
          ?.toString();

      setState(() {
        _addresses = addresses;
        _loading = false;
        final current = _selectedId;
        final stillThere = current != null &&
            addresses.any(
                (address) => address['id']?.toString() == current.toString());
        if (!stillThere) {
          _selectedId = defaultId != null
              ? int.tryParse(defaultId)
              : (addresses.isEmpty ? null : (addresses.first['id'] as num?)?.toInt());
        }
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
        _error = 'Could not load your addresses. Check your connection.';
      });
    }
  }

  Map<String, dynamic>? get _selectedAddress {
    for (final address in _addresses) {
      if (address['id']?.toString() == _selectedId?.toString()) return address;
    }
    return _addresses.isEmpty ? null : _addresses.first;
  }

  String _line(Map<String, dynamic> address) => [
        address['street'],
        address['barangay'],
        address['municipality'],
        address['province'],
        address['postal_code'],
      ]
          .map((value) => (value ?? '').toString().trim())
          .where((value) => value.isNotEmpty)
          .join(', ');

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? _T.error : _T.secondary,
        ),
      );
  }

  Future<void> _openAddEdit([Map<String, dynamic>? address]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MockupAddEditAddressScreen(address: address),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(Map<String, dynamic> address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete this address?',
            style: _T.headlineSm.copyWith(fontSize: 16)),
        content: Text(
          _line(address),
          style: _T.bodyMd.copyWith(color: _T.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: _T.error)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await BuyerApi.instance.deleteAddress((address['id'] as num).toInt());
      _snack('Address removed.');
      await _load();
    } on BuyerApiException catch (error) {
      _snack(error.message, error: true);
    } catch (_) {
      _snack('Could not remove this address.', error: true);
    }
  }

  Future<void> _makeDefault(Map<String, dynamic> address) async {
    try {
      await BuyerApi.instance.setDefaultAddress((address['id'] as num).toInt());
      _snack('Default address updated.');
      await _load();
    } on BuyerApiException catch (error) {
      _snack(error.message, error: true);
    } catch (_) {
      _snack('Could not set the default address.', error: true);
    }
  }

  void _choose(Map<String, dynamic> address) {
    if (widget.selectable) {
      setState(() => _selectedId = (address['id'] as num?)?.toInt());
      return;
    }
    _openAddEdit(address);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _T.background,
      appBar: _buildAppBar(context),
      body: RefreshIndicator(
        color: _T.primaryContainer,
        onRefresh: _load,
        child: _buildBody(),
      ),
      bottomNavigationBar: widget.selectable
          ? _buildBottomBar()
          : const BuyerNavBar(current: BuyerTab.account),
    );
  }

  // ----------------------------------------------------------
  // App bar (+ delivery network banner)
  // ----------------------------------------------------------
  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: _T.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      toolbarHeight: 60,
      foregroundColor: _T.primary,
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back, color: _T.primary),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: const Text('Delivery Addresses', style: _T.headlineSm),
      actions: [
        IconButton(
          tooltip: 'Add address',
          icon: const Icon(Icons.add, color: _T.primary),
          onPressed: () => _openAddEdit(),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(36),
        child: Container(
          height: 36,
          color: _T.surfaceLow,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: _T.secondary,
                ),
              ),
              const SizedBox(width: 6),
              Text('NUVORA Delivery Network',
                  style: _T.labelMd.copyWith(color: _T.primary)),
              const SizedBox(width: 6),
              Text('•', style: _T.bodySm.copyWith(color: _T.outline)),
              const SizedBox(width: 6),
              Text('Philippines', style: _T.bodySm),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _T.secondaryFixed.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('Active',
                    style: _T.labelSm.copyWith(color: _T.secondary)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _T.primaryContainer),
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.cloud_off_rounded, size: 40, color: _T.secondary),
          const SizedBox(height: 12),
          Text('Addresses could not load',
              textAlign: TextAlign.center, style: _T.headlineSm),
          const SizedBox(height: 6),
          Text(_error!,
              textAlign: TextAlign.center,
              style: _T.bodyMd.copyWith(color: _T.onSurfaceVariant)),
          const SizedBox(height: 14),
          Center(
            child: OutlinedButton(
              onPressed: _load,
              child: const Text('Try again'),
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _buildAddNewCard(),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'SAVED ADDRESSES (${_addresses.length})',
              style: _T.labelSm.copyWith(
                  color: _T.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9),
            ),
            if (widget.selectable)
              Text('Tap card to select',
                  style: _T.bodySm.copyWith(color: _T.outline)),
          ],
        ),
        const SizedBox(height: 12),
        if (_addresses.isEmpty)
          _buildEmptyState()
        else
          for (int i = 0; i < _addresses.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _buildAddressTile(_addresses[i]),
          ],
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _T.surfaceLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _T.outlineVariant.withOpacity(0.5)),
      ),
      child: Column(
        children: [
          const Icon(Icons.location_off_outlined,
              size: 34, color: _T.secondary),
          const SizedBox(height: 10),
          Text('No saved addresses yet',
              style: _T.headlineSm.copyWith(fontSize: 16)),
          const SizedBox(height: 4),
          const Text(
            'Add the address where you want your NUVORA orders delivered.',
            textAlign: TextAlign.center,
            style: _T.bodySm,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _openAddEdit(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add address'),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // "Add a new delivery address" dashed card
  // ----------------------------------------------------------
  Widget _buildAddNewCard() {
    return Material(
      color: _T.surfaceLowest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openAddEdit(),
        child: CustomPaint(
          foregroundPainter: _DashedBorderPainter(
            color: _T.outlineVariant.withOpacity(0.7),
            radius: 16,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: _T.surfaceLow,
                  ),
                  child: const Icon(Icons.add,
                      size: 22, color: _T.primaryContainer),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Add a New Delivery Address',
                          style: _T.labelLg.copyWith(color: _T.primary)),
                      const SizedBox(height: 2),
                      const Text('Set up express delivery destination',
                          style: _T.bodySm),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, size: 20, color: _T.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // Address card
  // ----------------------------------------------------------
  Widget _buildAddressTile(Map<String, dynamic> address) {
    final id = (address['id'] as num?)?.toInt();
    final selected = widget.selectable && _selectedId == id;
    final isDefault = address['is_default'] == true;

    return GestureDetector(
      onTap: () => _choose(address),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _T.surfaceLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? _T.primaryContainer
                : _T.outlineVariant.withOpacity(0.5),
            width: selected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: selected ? const Color(0x14173628) : _T.shadow,
              blurRadius: selected ? 20 : 16,
              spreadRadius: -2,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.selectable) ...[
              Container(
                width: 20,
                height: 20,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? _T.primaryContainer : Colors.transparent,
                  border: Border.all(
                    color:
                        selected ? _T.primaryContainer : _T.outlineVariant,
                    width: 2,
                  ),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _T.surfaceLowest,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _chip(
                        (address['label'] ?? 'Home').toString(),
                        bg: selected ? _T.primaryContainer : _T.surfaceLow,
                        fg: selected ? Colors.white : _T.onSurfaceVariant,
                        horizontal: 10,
                      ),
                      if (isDefault)
                        _chip(
                          'Default',
                          bg: _T.secondaryFixed,
                          fg: _T.onSecondaryFixedVariant,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(
                      text: (address['full_name'] ?? '').toString(),
                      style: _T.labelLg.copyWith(color: _T.primary),
                      children: [
                        TextSpan(
                          text: '  |  ',
                          style: _T.bodyMd.copyWith(
                              color: _T.outline,
                              fontWeight: FontWeight.w400),
                        ),
                        TextSpan(
                          text: (address['mobile'] ?? '').toString(),
                          style: _T.bodyMd.copyWith(
                              color: _T.onSurfaceVariant,
                              fontWeight: FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(_line(address),
                      style: _T.bodyMd.copyWith(height: 1.35)),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: 'Edit address',
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: selected ? _T.primary : _T.outline,
                    ),
                    onPressed: () => _openAddEdit(address),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Address options',
                  padding: EdgeInsets.zero,
                  icon:
                      const Icon(Icons.more_vert, size: 18, color: _T.outline),
                  onSelected: (value) {
                    if (value == 'default') _makeDefault(address);
                    if (value == 'delete') _delete(address);
                  },
                  itemBuilder: (_) => [
                    if (!isDefault)
                      const PopupMenuItem(
                        value: 'default',
                        child: Text('Set as default'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete address'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text,
      {required Color bg, required Color fg, double horizontal = 8}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: _T.labelSm.copyWith(color: fg)),
    );
  }

  // ----------------------------------------------------------
  // Bottom action dock (checkout selection only)
  // ----------------------------------------------------------
  Widget _buildBottomBar() {
    final address = _selectedAddress;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xF2FCF9F8), // surface @ 95%
        boxShadow: [
          BoxShadow(
            color: Color(0x0F173628),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed:
                      address == null ? null : () => Navigator.pop(context, address),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _T.primaryContainer,
                    disabledBackgroundColor:
                        _T.primaryContainer.withOpacity(0.5),
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white,
                    elevation: 3,
                    shadowColor: const Color(0x66173628),
                    padding: const EdgeInsets.symmetric(
                        vertical: 15, horizontal: 24),
                    shape: const StadiumBorder(),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Use Selected Address',
                          style: _T.labelLg.copyWith(color: Colors.white)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock_outline,
                      size: 14, color: _T.secondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '256-bit encrypted address privacy protection',
                      textAlign: TextAlign.center,
                      style: _T.labelSm.copyWith(
                          color: _T.outline, fontWeight: FontWeight.w400),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------
// Dashed rounded border for the "Add new address" card
// ------------------------------------------------------------
class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      ));

    const dash = 7.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final end = (d + dash).clamp(0, metric.length).toDouble();
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}
