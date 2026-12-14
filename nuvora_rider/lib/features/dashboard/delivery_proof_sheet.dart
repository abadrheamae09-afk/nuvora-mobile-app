import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/data/rider_work.dart';

const _secondary = Color(0xFF006C49);
const _forestDeep = Color(0xFF001D10);
const _outline = Color(0xFF727973);
const _border = Color(0xFFDCE5DE);
const _surfaceLow = Color(0xFFEDF6EF);
const _danger = Color(0xFFBA1A1A);

/// What the card's proof sheet hands back to the delivered action.
class DeliveryProofResult {
  const DeliveryProofResult({
    required this.recipientName,
    required this.photoPath,
    this.cashCollected,
  });

  final String recipientName;
  final String photoPath;
  final double? cashCollected;
}

/// The same proof of delivery the parcel page asks for: recipient name, a
/// handover photo and, for COD parcels, the exact cash collected.
///
/// When [cashCollected] is passed the cash was already recorded in the payment
/// step, so this sheet asks only for the recipient and the photo instead of
/// asking for the same amount twice.
class DeliveryProofSheet extends StatefulWidget {
  const DeliveryProofSheet({
    super.key,
    required this.parcel,
    this.cashCollected,
  });

  final RiderParcel parcel;
  final double? cashCollected;

  @override
  State<DeliveryProofSheet> createState() => _DeliveryProofSheetState();
}

class _DeliveryProofSheetState extends State<DeliveryProofSheet> {
  final _recipient = TextEditingController();
  final _cash = TextEditingController();
  XFile? _photo;
  String? _error;
  bool _picking = false;

  @override
  void dispose() {
    _recipient.dispose();
    _cash.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final captured = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (!mounted || captured == null) return;
      if (await captured.length() > 5 * 1024 * 1024) {
        if (mounted) setState(() => _error = 'Photo must be 5 MB or smaller.');
        return;
      }
      if (mounted) {
        setState(() {
          _photo = captured;
          _error = null;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = source == ImageSource.camera
            ? 'Could not open the camera. Check camera permission and retry.'
            : 'Could not open the gallery. Check photo permission and retry.';
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _submit() {
    final name = _recipient.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Enter the name of the person who received it.');
      return;
    }
    if (_photo == null) {
      setState(() => _error = 'Take or choose a delivery photo.');
      return;
    }

    double? cash = widget.cashCollected;
    final due = widget.parcel.cashToCollect;
    if (due != null && cash == null) {
      final entered = double.tryParse(_cash.text.trim());
      if (entered == null || (entered - due).abs() >= 0.005) {
        setState(() {
          _error = 'Enter exactly ₱${due.toStringAsFixed(2)} cash collected.';
        });
        return;
      }
      cash = entered;
    }

    Navigator.pop(
      context,
      DeliveryProofResult(
        recipientName: name,
        photoPath: _photo!.path,
        cashCollected: cash,
      ),
    );
  }

  InputDecoration _decoration(String label, String hint) => InputDecoration(
    labelText: label,
    hintText: hint,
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
  );

  @override
  Widget build(BuildContext context) {
    final due = widget.parcel.cashToCollect;
    final askForCash = due != null && widget.cashCollected == null;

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
                  'Proof of delivery',
                  style: TextStyle(
                    color: _forestDeep,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Hand ${widget.parcel.tracking} to the buyer, then record who '
                  'received it.',
                  style: const TextStyle(
                    color: _outline,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _recipient,
                  textCapitalization: TextCapitalization.words,
                  decoration: _decoration('Received by', 'Recipient name'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _picking
                            ? null
                            : () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _picking
                            ? null
                            : () => _pick(ImageSource.gallery),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
                if (_photo != null) ...[
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: _secondary,
                        size: 18,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Delivery photo ready',
                        style: TextStyle(
                          color: _secondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
                if (askForCash) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _cash,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: _decoration(
                      'Cash collected',
                      '₱${due.toStringAsFixed(2)}',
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
                    onPressed: _submit,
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
                    child: const Text('Mark as delivered'),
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
