// ============================================================
// buyer_cancel_order_sheet.dart
// Real order cancellation: pick a reason, add optional remarks,
// confirm, then POST /api/buyer/orders/{id}/cancel.
//
// The backend only accepts this while the order has not shipped,
// so the sheet is only opened from an order the API marks as
// cancellable. It returns `true` when the order was cancelled so
// the details screen can refresh.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';

const List<String> buyerCancelReasons = [
  'I changed my mind',
  'Found a cheaper price elsewhere',
  'Ordered by mistake',
  'Shipping takes too long',
  'Payment issues',
  'Other',
];

class _C {
  static const background = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const primary = Color(0xFF173628);
  static const onSurfaceVariant = Color(0xFF424844);
  static const danger = Color(0xFFB3261E);
  static const dangerSoft = Color(0xFFFFDAD6);

  static const sans = 'PlusJakartaSans';
  static const serif = 'PlayfairDisplay';
}

TextStyle _sans({
  double size = 13,
  FontWeight weight = FontWeight.w400,
  Color color = _C.primary,
  double? height,
}) =>
    TextStyle(
      fontFamily: _C.sans,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

/// Opens the cancellation sheet. Completes with `true` when the order was
/// cancelled successfully, otherwise `null`.
Future<bool?> showBuyerCancelOrderSheet(
  BuildContext context, {
  required int orderId,
  String? orderNumber,
  String? storeName,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8C173628),
    builder: (_) => _BuyerCancelOrderSheet(
      orderId: orderId,
      orderNumber: orderNumber,
      storeName: storeName,
    ),
  );
}

class _BuyerCancelOrderSheet extends StatefulWidget {
  const _BuyerCancelOrderSheet({
    required this.orderId,
    this.orderNumber,
    this.storeName,
  });

  final int orderId;
  final String? orderNumber;
  final String? storeName;

  @override
  State<_BuyerCancelOrderSheet> createState() =>
      _BuyerCancelOrderSheetState();
}

class _BuyerCancelOrderSheetState extends State<_BuyerCancelOrderSheet> {
  int? _selectedReason;
  final _remarksCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selectedReason == null) {
      setState(() => _error = 'Please select a reason for cancelling.');
      return;
    }

    final confirmed = await _confirmDialog();
    if (confirmed != true || !mounted) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await BuyerApi.instance.cancelOrder(
        widget.orderId,
        reason: buyerCancelReasons[_selectedReason!],
        remarks: _remarksCtrl.text,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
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
        _error = 'Could not cancel this order. Check your connection.';
      });
    }
  }

  Future<bool?> _confirmDialog() {
    return showDialog<bool>(
      context: context,
      barrierColor: const Color(0x8C173628),
      builder: (dialogContext) => Dialog(
        backgroundColor: _C.card,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: _C.dangerSoft,
                ),
                child: const Icon(Icons.warning_amber_rounded,
                    size: 26, color: _C.danger),
              ),
              const SizedBox(height: 12),
              Text(
                'Cancel this order?',
                style: TextStyle(
                  fontFamily: _C.serif,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: _C.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'This cannot be undone. The store will be notified that you '
                'cancelled the order and why.',
                textAlign: TextAlign.center,
                style: _sans(
                  size: 13,
                  height: 1.45,
                  color: _C.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _C.danger,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  child: Text('Yes, cancel order',
                      style: _sans(
                        size: 14,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      )),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: TextButton.styleFrom(
                    backgroundColor: _C.surfaceLow,
                    foregroundColor: _C.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  child: Text('Keep my order',
                      style: _sans(
                        size: 14,
                        weight: FontWeight.w600,
                        color: _C.primary,
                      )),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        decoration: const BoxDecoration(
          color: _C.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _C.outlineVariant,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cancel order',
                          style: TextStyle(
                            fontFamily: _C.serif,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: _C.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if ((widget.orderNumber ?? '').isNotEmpty)
                              '#${widget.orderNumber}',
                            if ((widget.storeName ?? '').isNotEmpty)
                              widget.storeName!,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _sans(
                            size: 11,
                            color: _C.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close, color: _C.primary),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x1AC1C8C2)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDF4E3),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF1DFBE)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline,
                            size: 18, color: Color(0xFF8A6116)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Orders can only be cancelled before they are '
                            'shipped. The store sees your reason right away.',
                            style: _sans(
                              size: 12,
                              height: 1.45,
                              color: const Color(0xFF6C5217),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Text('Reason for cancellation',
                          style: _sans(
                            size: 13,
                            weight: FontWeight.w700,
                            color: _C.primary,
                          )),
                      const Spacer(),
                      Text('Required',
                          style: _sans(
                            size: 11,
                            weight: FontWeight.w600,
                            color: _C.danger,
                          )),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < buyerCancelReasons.length; i++)
                    Padding(
                      padding: EdgeInsets.only(
                          bottom: i == buyerCancelReasons.length - 1 ? 0 : 8),
                      child: _reasonTile(i),
                    ),
                  const SizedBox(height: 18),
                  Text('Additional remarks (optional)',
                      style: _sans(
                        size: 12,
                        weight: FontWeight.w600,
                        color: _C.onSurfaceVariant,
                      )),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _remarksCtrl,
                    maxLines: 3,
                    maxLength: 500,
                    style: _sans(size: 13, color: _C.primary),
                    decoration: InputDecoration(
                      hintText: 'Tell the store more…',
                      hintStyle: _sans(size: 12, color: _C.outline),
                      counterStyle: _sans(size: 10, color: _C.outline),
                      filled: true,
                      fillColor: _C.card,
                      contentPadding: const EdgeInsets.all(12),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: _C.outlineVariant.withValues(alpha: 0.6)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: _C.primary, width: 1.5),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: _sans(
                        size: 12,
                        weight: FontWeight.w600,
                        color: _C.danger,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: const BoxDecoration(
                color: _C.card,
                border: Border(top: BorderSide(color: Color(0x1AC1C8C2))),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _C.danger,
                          disabledBackgroundColor:
                              _C.danger.withValues(alpha: 0.6),
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 15),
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
                            : Text('Submit cancellation',
                                style: _sans(
                                  size: 14,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                )),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        style: TextButton.styleFrom(
                          foregroundColor: _C.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: const StadiumBorder(),
                        ),
                        child: Text('Keep my order',
                            style: _sans(
                              size: 13,
                              weight: FontWeight.w600,
                              color: _C.primary,
                            )),
                      ),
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

  Widget _reasonTile(int index) {
    final selected = _selectedReason == index;

    return Material(
      color: selected ? const Color(0xFFEFF4F0) : _C.card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _submitting
            ? null
            : () => setState(() {
                  _selectedReason = index;
                  _error = null;
                }),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? _C.primary
                  : _C.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? _C.primary : _C.outline,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _C.primary,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  buyerCancelReasons[index],
                  style: _sans(
                    size: 13,
                    weight: FontWeight.w500,
                    color: _C.primary,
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
