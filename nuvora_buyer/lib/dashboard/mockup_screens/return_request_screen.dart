// ============================================================
// return_request_screen.dart
// Start a return / refund for one delivered order item.
// Loads GET /api/buyer/orders/{order}/items/{item}/return, previews
// the refund with POST .../return/quote, and submits POST .../return.
// Returns true to the order page once a request has been created.
// ============================================================

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';

class _N {
  static const primary = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const danger = Color(0xFFB3261E);
  static const success = Color(0xFF2F855A);

  static const serifFamily = 'PlayfairDisplay';
  static const sansFamily = 'PlusJakartaSans';
}

TextStyle _serif({
  double size = 18,
  FontWeight weight = FontWeight.w600,
  Color color = _N.primary,
}) =>
    TextStyle(
      fontFamily: _N.serifFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );

TextStyle _sans({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _N.onSurface,
  double? height,
}) =>
    TextStyle(
      fontFamily: _N.sansFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

String _money(Object? value) {
  final amount = (value as num?)?.toDouble() ?? 0;
  final parts = amount.toStringAsFixed(2).split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '₱$whole.${parts.last}';
}

class BuyerReturnRequestScreen extends StatefulWidget {
  const BuyerReturnRequestScreen({
    super.key,
    required this.orderId,
    required this.itemId,
  });

  final int orderId;
  final int itemId;

  @override
  State<BuyerReturnRequestScreen> createState() =>
      _BuyerReturnRequestScreenState();
}

class _BuyerReturnRequestScreenState extends State<BuyerReturnRequestScreen> {
  final _detailsCtrl = TextEditingController();
  final _bankNameCtrl = TextEditingController();
  final _accountNameCtrl = TextEditingController();
  final _accountNumberCtrl = TextEditingController();
  final _picker = ImagePicker();

  Map<String, dynamic>? _context;
  Map<String, dynamic>? _quote;

  final List<BuyerUpload> _photos = [];
  int _quantity = 1;
  String _reason = '';
  String _type = 'refund_only';
  String _refundMethod = 'ewallet';
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  int _quoteSequence = 0;

  List<Map<String, dynamic>> get _reasons {
    final rows = _context?['reasons'];
    return [
      for (final row in (rows is List ? rows : const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  List<Map<String, dynamic>> get _types {
    final rows = _context?['types'];
    return [
      for (final row in (rows is List ? rows : const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  int get _maxQuantity => (_context?['max_quantity'] as num?)?.toInt() ?? 1;

  bool get _isCod => _context?['order'] is Map &&
      (_context!['order'] as Map)['is_cod'] == true;

  bool get _reasonNeedsPhoto {
    for (final reason in _reasons) {
      if (reason['key']?.toString() == _reason) {
        return reason['photo_required'] == true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _detailsCtrl.dispose();
    _bankNameCtrl.dispose();
    _accountNameCtrl.dispose();
    _accountNumberCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await BuyerApi.instance
          .returnContext(widget.orderId, widget.itemId);
      if (!mounted) return;

      final context = data['context'] is Map
          ? Map<String, dynamic>.from(data['context'] as Map)
          : data;
      final reasons = context['reasons'];
      final types = context['types'];

      setState(() {
        _context = context;
        _quantity = (_maxQuantity).clamp(1, _maxQuantity);
        if (reasons is List && reasons.isNotEmpty && reasons.first is Map) {
          _reason = (reasons.first as Map)['key']?.toString() ?? '';
        }
        if (types is List && types.isNotEmpty && types.first is Map) {
          _type = (types.first as Map)['key']?.toString() ?? 'refund_only';
        }
        _loading = false;
      });

      _refreshQuote();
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
        _error = 'Could not load the return details. Check your connection.';
      });
    }
  }

  Future<void> _refreshQuote() async {
    if (_reason.isEmpty) return;

    final sequence = ++_quoteSequence;

    try {
      final quote = await BuyerApi.instance.returnQuote(
        orderId: widget.orderId,
        itemId: widget.itemId,
        quantity: _quantity,
        reason: _reason,
      );
      if (!mounted || sequence != _quoteSequence) return;
      setState(() => _quote = quote);
    } catch (_) {
      if (!mounted || sequence != _quoteSequence) return;
      setState(() => _quote = null);
    }
  }

  Future<void> _pickPhoto() async {
    if (_photos.length >= 5) {
      _snack('You can add up to 5 photos.');
      return;
    }

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        _snack('Choose a photo smaller than 5 MB.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _photos.add(BuyerUpload(
          bytes: bytes,
          name: picked.name.isEmpty ? 'return_photo.jpg' : picked.name,
        ));
      });
    } catch (_) {
      _snack('Could not open your photos.');
    }
  }

  Future<void> _submit() async {
    final details = _detailsCtrl.text.trim();

    if (_reason.isEmpty) {
      setState(() => _error = 'Choose a reason for the return.');
      return;
    }
    if (details.length < 10) {
      setState(() => _error =
          'Please describe the problem in at least 10 characters.');
      return;
    }
    if (_reasonNeedsPhoto && _photos.isEmpty) {
      setState(() => _error = 'Add at least one photo for this reason.');
      return;
    }
    if (_isCod) {
      if (_accountNameCtrl.text.trim().isEmpty ||
          _accountNumberCtrl.text.trim().isEmpty) {
        setState(() => _error =
            'Enter the refund account holder and account number.');
        return;
      }
      if (_refundMethod == 'bank' && _bankNameCtrl.text.trim().isEmpty) {
        setState(() => _error = 'Enter the bank name.');
        return;
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await BuyerApi.instance.submitReturn(
        orderId: widget.orderId,
        itemId: widget.itemId,
        quantity: _quantity,
        type: _type,
        reason: _reason,
        details: details,
        photos: _photos,
        refundMethod: _isCod ? _refundMethod : null,
        bankName: _isCod ? _bankNameCtrl.text.trim() : null,
        accountName: _isCod ? _accountNameCtrl.text.trim() : null,
        accountNumber: _isCod ? _accountNumberCtrl.text.trim() : null,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your return request has been submitted.'),
          backgroundColor: _N.primary,
        ),
      );
      Navigator.pop(context, true);
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not submit the return. Check your connection.';
      });
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: _N.danger),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _N.primary,
        title: Text('Return / Refund', style: _serif(size: 19)),
      ),
      body: _buildBody(),
      bottomNavigationBar: const BuyerNavBar(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _N.primary),
      );
    }

    final context = _context;
    if (context == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          const Icon(Icons.cloud_off_rounded, size: 42, color: _N.secondary),
          const SizedBox(height: 12),
          Text('Return details could not load',
              textAlign: TextAlign.center, style: _serif(size: 18)),
          const SizedBox(height: 6),
          Text(_error ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: _sans(size: 12, color: _N.outline)),
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ),
        ],
      );
    }

    final canOpen = context['can_open_return'] == true;

    if (!canOpen) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _buildItemCard(context),
          const SizedBox(height: 14),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Return unavailable', style: _serif(size: 17)),
                const SizedBox(height: 8),
                Text(
                  context['active_request_id'] != null
                      ? 'There is already an open return for this item.'
                      : 'You can request a return after the item is delivered, '
                          'within the return window.',
                  style: _sans(size: 12.5, color: _N.outline, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _buildItemCard(context),
        const SizedBox(height: 14),
        _buildQuantityCard(),
        const SizedBox(height: 14),
        _buildReasonCard(),
        const SizedBox(height: 14),
        _buildTypeCard(),
        const SizedBox(height: 14),
        _buildDetailsCard(),
        const SizedBox(height: 14),
        _buildPhotosCard(),
        if (_isCod) ...[
          const SizedBox(height: 14),
          _buildRefundAccountCard(),
        ],
        const SizedBox(height: 14),
        _buildQuoteCard(),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: _sans(size: 12.5, color: _N.danger)),
        ],
        const SizedBox(height: 18),
        SizedBox(
          height: 50,
          child: FilledButton(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: _N.primary,
              disabledBackgroundColor: _N.outlineVariant,
              shape: const StadiumBorder(),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Submit Return Request',
                    style: _sans(
                      size: 14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildItemCard(Map<String, dynamic> context) {
    final item = context['item'] is Map
        ? Map<String, dynamic>.from(context['item'] as Map)
        : <String, dynamic>{};
    final name = (item['name'] ?? 'Product').toString();
    final store = (item['store_name'] ?? 'NUVORA Store').toString();
    final price = item['price'];
    final deadline = context['return_deadline']?.toString();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 62,
                  height: 62,
                  child: BuyerProductImage(
                    url: item['image'],
                    label: name,
                    iconSize: 22,
                    backgroundColor: _N.sageWash,
                    placeholderColor: _N.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _sans(size: 13.5, weight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('$store · ${_money(price)}',
                        style: _sans(size: 11.5, color: _N.outline)),
                  ],
                ),
              ),
            ],
          ),
          if (deadline != null && deadline.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.schedule, size: 14, color: _N.secondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Return window ends $deadline',
                      style: _sans(size: 11.5, color: _N.secondary)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuantityCard() {
    return _card(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Quantity to return',
                    style: _sans(size: 13, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('You bought $_maxQuantity',
                    style: _sans(size: 11.5, color: _N.outline)),
              ],
            ),
          ),
          _stepperButton(Icons.remove, _quantity > 1,
              () => _changeQuantity(_quantity - 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('$_quantity',
                style: _sans(size: 15, weight: FontWeight.w700)),
          ),
          _stepperButton(Icons.add, _quantity < _maxQuantity,
              () => _changeQuantity(_quantity + 1)),
        ],
      ),
    );
  }

  Widget _stepperButton(IconData icon, bool enabled, VoidCallback onTap) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled ? _N.primary : _N.outlineVariant,
          ),
        ),
        child: Icon(icon,
            size: 16, color: enabled ? _N.primary : _N.outlineVariant),
      ),
    );
  }

  void _changeQuantity(int quantity) {
    setState(() => _quantity = quantity);
    _refreshQuote();
  }

  Widget _buildReasonCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reason', style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _reason.isEmpty ? null : _reason,
            isExpanded: true,
            style: _sans(size: 13),
            decoration: _inputDecoration(),
            items: [
              for (final reason in _reasons)
                DropdownMenuItem(
                  value: reason['key']?.toString(),
                  child: Text(reason['label']?.toString() ?? '',
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _reason = value);
              _refreshQuote();
            },
          ),
          if (_reasonNeedsPhoto) ...[
            const SizedBox(height: 8),
            Text('A photo is required for this reason.',
                style: _sans(size: 11, color: _N.danger)),
          ],
        ],
      ),
    );
  }

  Widget _buildTypeCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How should this be resolved?',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final type in _types)
            _choiceTile(
              label: type['label']?.toString() ?? '',
              selected: _type == type['key']?.toString(),
              onTap: () => setState(
                  () => _type = type['key']?.toString() ?? _type),
            ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What went wrong?',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(
            controller: _detailsCtrl,
            maxLines: 4,
            maxLength: 500,
            style: _sans(size: 13),
            decoration: _inputDecoration(
              hint: 'Describe the problem in at least 10 characters.',
            ).copyWith(counterStyle: _sans(size: 10.5, color: _N.outline)),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Photos', style: _sans(size: 13, weight: FontWeight.w700)),
              if (_reasonNeedsPhoto)
                Text(' (required)',
                    style: _sans(size: 12, color: _N.danger)),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 72,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final photo in _photos)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: Image.memory(
                          Uint8List.fromList(photo.bytes),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                InkWell(
                  onTap: _pickPhoto,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: _N.sageWash,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _N.outlineVariant),
                    ),
                    child: const Icon(Icons.add_a_photo_outlined,
                        size: 22, color: _N.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Up to 5 photos, 5 MB each.',
              style: _sans(size: 11, color: _N.outline)),
        ],
      ),
    );
  }

  Widget _buildRefundAccountCard() {
    final isBank = _refundMethod == 'bank';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Where should the refund go?',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            'This order was paid on delivery, so the refund is sent to your '
            'e-wallet or bank account.',
            style: _sans(size: 11.5, color: _N.outline, height: 1.5),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _choiceTile(
                  label: 'E-wallet',
                  selected: _refundMethod == 'ewallet',
                  onTap: () => setState(() => _refundMethod = 'ewallet'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _choiceTile(
                  label: 'Bank',
                  selected: _refundMethod == 'bank',
                  onTap: () => setState(() => _refundMethod = 'bank'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _accountNameCtrl,
            style: _sans(size: 13),
            decoration: _inputDecoration(hint: 'Account holder name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _accountNumberCtrl,
            style: _sans(size: 13),
            keyboardType: TextInputType.number,
            decoration: _inputDecoration(
              hint: isBank ? 'Account number' : 'E-wallet number',
            ),
          ),
          if (isBank) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _bankNameCtrl,
              style: _sans(size: 13),
              decoration: _inputDecoration(hint: 'Bank name'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuoteCard() {
    final quote = _quote;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Refund estimate',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (quote == null)
            Text('Choose a reason and quantity to see the refund.',
                style: _sans(size: 11.5, color: _N.outline))
          else ...[
            _quoteRow('Item refund', quote['refund_amount']),
            const SizedBox(height: 6),
            _quoteRow('Shipping refund', quote['shipping_refund']),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1, color: Color(0xFFE8E4E2)),
            ),
            _quoteRow('Total refund', quote['total_refund'], bold: true),
            const SizedBox(height: 4),
            Text(
              'Final amount is confirmed by the seller after the item is '
              'inspected.',
              style: _sans(size: 10.5, color: _N.outline, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quoteRow(String label, Object? value, {bool bold = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style: _sans(
                size: bold ? 13 : 12,
                weight: bold ? FontWeight.w700 : FontWeight.w400,
              )),
        ),
        Text(
          _money(value),
          style: _sans(
            size: bold ? 14 : 12,
            weight: bold ? FontWeight.w700 : FontWeight.w600,
            color: bold ? _N.success : _N.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _choiceTile({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 19,
              color: selected ? _N.primary : _N.outline,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: _sans(
                  size: 12.5,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: _sans(size: 12.5, color: _N.outline),
      filled: true,
      fillColor: _N.surfaceLow,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x4DC1C8C2)),
      ),
      child: child,
    );
  }
}
