import 'package:flutter/material.dart';

import '../../core/data/buyer_contact.dart';
import '../../core/data/rider_work.dart';

const _secondary = Color(0xFF006C49);
const _forestDeep = Color(0xFF001D10);
const _outline = Color(0xFF727973);
const _border = Color(0xFFDCE5DE);
const _surfaceLow = Color(0xFFEDF6EF);
const _danger = Color(0xFFBA1A1A);
const _mintSoft = Color(0xFFDDF4E6);

/// What the payment step hands to the proof of delivery.
///
/// [cashCollected] is null for a prepaid parcel, because nothing is collected
/// at the door.
class PaymentCollectionResult {
  const PaymentCollectionResult({this.cashCollected});

  final double? cashCollected;
}

/// The payment step that comes before the proof of delivery.
///
/// A cash-on-delivery parcel shows the exact amount the Station Hub expects
/// and asks the rider to record what the buyer handed over. A prepaid parcel
/// only confirms that nothing is collected, so the rider never invents an
/// amount.
class PaymentCollectionSheet extends StatefulWidget {
  const PaymentCollectionSheet({super.key, required this.parcel});

  final RiderParcel parcel;

  @override
  State<PaymentCollectionSheet> createState() => _PaymentCollectionSheetState();
}

class _PaymentCollectionSheetState extends State<PaymentCollectionSheet> {
  final _cash = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final due = widget.parcel.cashToCollect;
    if (due != null) _cash.text = due.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  void _continue() {
    final due = widget.parcel.cashToCollect;

    if (due == null) {
      Navigator.pop(
        context,
        const PaymentCollectionResult(),
      );
      return;
    }

    final entered = double.tryParse(_cash.text.trim().replaceAll(',', ''));
    if (entered == null || (entered - due).abs() >= 0.005) {
      setState(() {
        _error = 'Enter exactly ${pesoLabel(due)} cash collected.';
      });
      return;
    }

    Navigator.pop(context, PaymentCollectionResult(cashCollected: due));
  }

  @override
  Widget build(BuildContext context) {
    final due = widget.parcel.cashToCollect;
    final isCod = due != null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Collect payment',
                  style: TextStyle(
                    color: _forestDeep,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isCod
                      ? 'Collect the cash for ${widget.parcel.tracking} before '
                            'handing the parcel over.'
                      : 'This parcel was paid online, so there is nothing to '
                            'collect at the door.',
                  style: const TextStyle(
                    color: _outline,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: isCod ? _surfaceLow : _mintSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isCod ? 'CASH ON DELIVERY' : 'PAYMENT STATUS',
                        style: const TextStyle(
                          color: _outline,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isCod ? pesoLabel(due) : 'Paid online',
                        style: const TextStyle(
                          color: _forestDeep,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isCod) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _cash,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Cash received',
                      hintText: pesoLabel(due),
                      filled: true,
                      fillColor: _surfaceLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _border),
                      ),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: _danger,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: _continue,
                    style: FilledButton.styleFrom(
                      backgroundColor: _secondary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Continue to proof of delivery'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
