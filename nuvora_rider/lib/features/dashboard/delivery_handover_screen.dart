import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/data/buyer_contact.dart';
import '../../core/data/delivery_handover.dart';
import '../../core/data/delivery_time.dart';
import '../../core/data/phone_launcher.dart';
import '../../core/data/rider_work.dart';
import '../../core/maps/live_location.dart';

/// Colours kept in step with the pickup, drop-off and out-for-delivery screens.
class _Palette {
  static const forest = Color(0xFF143224);
  static const forestEnd = Color(0xFF0B2619);
  static const forestDeep = Color(0xFF001D10);
  static const secondary = Color(0xFF006C49);
  static const mint = Color(0xFF6FFBBE);
  static const mintInk = Color(0xFF005236);
  static const mintSoft = Color(0xFFDDF4E6);
  static const background = Color(0xFFF3FCF5);
  static const surfaceLow = Color(0xFFEDF6EF);
  static const surface = Color(0xFFE7F0E9);
  static const border = Color(0xFFDCE5DE);
  static const cream = Color(0xFFFBF8EF);
  static const creamBorder = Color(0xFFEDE6D2);
  static const ink = Color(0xFF151D19);
  static const inkVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const onForestMuted = Color(0xFF9DB9A9);
  static const warnInk = Color(0xFF8A5A00);
  static const error = Color(0xFFBA1A1A);
}

const double _radius = 18;

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(_radius),
  border: Border.all(color: _Palette.border),
  boxShadow: const [
    BoxShadow(color: Color(0x0A143224), blurRadius: 16, offset: Offset(0, 4)),
  ],
);

/// Phase 4 of 4: the rider is at the buyer's door and records the handover.
///
/// The cash counted, the photo and the signature are all required before the
/// single request can be sent. That request completes the parcel through the
/// existing delivered status, so the buyer, the seller and the hub keep seeing
/// exactly the same flow as before.
class DeliveryHandoverScreen extends StatefulWidget {
  const DeliveryHandoverScreen({
    super.key,
    required this.parcel,
    this.onIssue,
    this.onReschedule,
    this.onCompleted,
  });

  final RiderParcel parcel;

  /// The existing issue / customer-refused flow, owned by the parcel page.
  final Future<void> Function()? onIssue;

  /// The existing reschedule-attempt flow, owned by the parcel page.
  final Future<void> Function()? onReschedule;

  /// Called after the server confirmed the delivery.
  final VoidCallback? onCompleted;

  @override
  State<DeliveryHandoverScreen> createState() => _DeliveryHandoverScreenState();
}

class _DeliveryHandoverScreenState extends State<DeliveryHandoverScreen> {
  final _amount = TextEditingController();
  final _recipient = TextEditingController();

  /// Strokes of the signature pad, each a list of points.
  final List<List<Offset>> _strokes = [];

  final _photoKey = GlobalKey();
  final _signatureKey = GlobalKey();

  XFile? _photo;
  DateTime? _capturedAt;
  DateTime? _signedAt;
  double? _gpsLatitude;
  double? _gpsLongitude;

  bool _submitting = false;
  bool _delivered = false;
  String? _error;

  RiderParcel get _parcel => widget.parcel;
  double? get _expected => _parcel.cashToCollect;
  bool get _isCod => _expected != null;

  double? get _received => double.tryParse(
    _amount.text.trim().replaceAll(',', '').replaceAll('₱', ''),
  );

  bool get _hasSignature => _strokes.any((stroke) => stroke.length > 1);

  bool get _amountComplete => cashCoversTotal(_expected, _received);

  bool get _canSubmit =>
      !_submitting &&
      !_delivered &&
      _photo != null &&
      _hasSignature &&
      _recipient.text.trim().length >= 2 &&
      _amountComplete;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
    _recipient.addListener(() => setState(() {}));
    _readGps();
  }

  @override
  void dispose() {
    _amount.dispose();
    _recipient.dispose();
    super.dispose();
  }

  /// A GPS fix for the photo stamp. A refused permission simply leaves the
  /// stamp without a location instead of blocking the handover.
  Future<void> _readGps() async {
    final state = await RiderLocationService.instance.current();
    final point = state.point;
    if (!mounted || point == null) return;
    setState(() {
      _gpsLatitude = point.latitude;
      _gpsLongitude = point.longitude;
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Camera ────────────────────────────────────────────────────────────────

  Future<void> _openCamera() async {
    try {
      final captured = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1280,
        maxHeight: 1280,
      );
      if (captured == null || !mounted) return;

      // Reduced before upload, and kept on the phone until the request works.
      final bytes = await captured.length();
      if (!mounted) return;
      if (bytes > 5 * 1024 * 1024) {
        setState(() => _error = 'Photo must be 5 MB or smaller. Retake it.');
        return;
      }

      setState(() {
        _photo = captured;
        _capturedAt = DateTime.now().toUtc();
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not open the camera. Check camera permission and retry.';
      });
    }
  }

  /// The photo with the real date, time, waybill and GPS printed on it.
  ///
  /// Falls back to the untouched photo when the phone cannot capture the
  /// composited frame, so the rider is never blocked by the stamp.
  Future<String?> _composedPhotoPath() async {
    final original = _photo?.path;
    if (original == null) return null;

    final boundary =
        _photoKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return original;

    try {
      final image = await boundary.toImage(pixelRatio: 1.4);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return original;

      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/pod_${_parcel.id}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes.buffer.asUint8List());
      return file.path;
    } catch (_) {
      return original;
    }
  }

  Future<String?> _signaturePath() async {
    final boundary =
        _signatureKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;

    try {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return null;

      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/signature_${_parcel.id}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes.buffer.asUint8List());
      return file.path;
    } catch (_) {
      return null;
    }
  }

  // ── Signature pad ─────────────────────────────────────────────────────────

  void _startStroke(Offset point) {
    setState(() {
      _strokes.add(<Offset>[point]);
      _signedAt = DateTime.now().toUtc();
      _error = null;
    });
  }

  void _extendStroke(Offset point) {
    if (_strokes.isEmpty) return;
    setState(() => _strokes.last.add(point));
  }

  void _clearSignature() {
    setState(() {
      _strokes.clear();
      _signedAt = null;
      _error = null;
    });
  }

  // ── Submit ────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (_submitting || _delivered) return;

    if (!_canSubmit) {
      setState(() {
        _error = _isCod && !_amountComplete
            ? 'The amount received must cover the ${pesoLabel(_expected!)} COD total.'
            : 'Add the photo, the recipient name and the signature first.';
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Complete this delivery?',
          style: TextStyle(
            color: _Palette.forestDeep,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Confirm that ${_parcel.tracking} was handed to '
          '${_recipient.text.trim()}. The buyer, the seller and your Station '
          'Hub will see it as delivered.',
          style: const TextStyle(color: _Palette.inkVariant, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: _Palette.outline),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: _Palette.secondary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirm handover'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // Blocks a second tap while the request is in flight.
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final photoPath = await _composedPhotoPath();
      final signaturePath = await _signaturePath();

      if (photoPath == null || signaturePath == null) {
        setState(() {
          _submitting = false;
          _error = 'Retake the photo and sign again, then retry.';
        });
        return;
      }

      await DeliveryFlowStore.instance.completeHandover(
        deliveryId: _parcel.id,
        recipientName: _recipient.text.trim(),
        photoPath: photoPath,
        signaturePath: signaturePath,
        cashReceived: _isCod ? _received : null,
        latitude: _gpsLatitude,
        longitude: _gpsLongitude,
        capturedAt: _capturedAt,
      );

      await RiderWorkStore.instance.refreshParcels();
      if (!mounted) return;

      setState(() {
        _submitting = false;
        _delivered = true;
      });
      widget.onCompleted?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error is Exception
            ? error.toString().replaceFirst('Exception: ', '')
            : 'Could not save the handover. Your photo and signature are still '
                  'on this phone — retry.';
      });
    }
  }

  String _money(double value) => pesoLabel(value);

  String get _timeSigned => _signedAt == null
      ? ''
      : 'Signed ${phTimeLabel(_signedAt!)}';

  @override
  Widget build(BuildContext context) {
    if (_delivered) return _buildDelivered();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Column(
                  children: [
                    _buildBuyerCard(),
                    const SizedBox(height: 16),
                    _buildPaymentCard(),
                    const SizedBox(height: 16),
                    _buildProofCard(),
                    const SizedBox(height: 16),
                    _buildSignatureCard(),
                    const SizedBox(height: 16),
                    _buildTimelineCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _buildBottomBar(),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final topInset = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(32),
          bottomRight: Radius.circular(32),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_Palette.forest, _Palette.forestEnd],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x2E001D10),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  children: [
                    _circleButton(
                      icon: Icons.arrow_back_rounded,
                      label: 'Back',
                      onTap: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _Palette.mintSoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Handover in Progress',
                        style: TextStyle(
                          color: _Palette.mintInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'AWB #${_parcel.tracking.trim().isEmpty ? '—' : _parcel.tracking.trim()}'
              ' · PH',
              style: const TextStyle(
                color: _Palette.onForestMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Delivered to Buyer',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'PHASE 4 OF 4: HANDOVER',
              style: TextStyle(
                color: Color(0xFFADCEBA),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var index = 0; index < 4; index++) ...[
                  Expanded(
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        color: _Palette.mint,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  if (index != 3) const SizedBox(width: 6),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.white.withAlpha(26),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  // ── Buyer ────────────────────────────────────────────────────────────────

  Widget _buildBuyerCard() {
    final name = _parcel.buyer.trim();
    final number = cleanPhoneNumber(_parcel.contact);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: _Palette.mintSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_outline_rounded,
              color: _Palette.mintInk,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Buyer' : name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                if (number != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    number,
                    style: const TextStyle(
                      color: _Palette.inkVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 3),
                  const Text(
                    'No buyer number available',
                    style: TextStyle(
                      color: _Palette.outline,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            height: 46,
            child: Semantics(
              button: true,
              label: 'Call buyer',
              child: Material(
                color: number == null ? _Palette.surface : _Palette.mintSoft,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: number == null
                      ? null
                      : () async {
                          final opened = await PhoneLauncher.call(
                            _parcel.contact,
                          );
                          if (!opened && mounted) {
                            _snack('Could not open the phone app.');
                          }
                        },
                  child: Icon(
                    Icons.call_outlined,
                    size: 21,
                    color: number == null
                        ? _Palette.outline
                        : _Palette.mintInk,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Payment collection ────────────────────────────────────────────────────

  Widget _buildPaymentCard() {
    if (!_isCod) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _Palette.mintSoft,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: _Palette.border),
        ),
        child: const Row(
          children: [
            Icon(Icons.verified_outlined, color: _Palette.secondary, size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Paid online, no cash to collect',
                style: TextStyle(
                  color: _Palette.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final expected = _expected!;
    final received = _received;
    final change = changeToReturn(expected, received);
    final valid = cashCoversTotal(expected, received);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 18,
                color: _Palette.secondary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'PAYMENT COLLECTION',
                  style: TextStyle(
                    color: _Palette.secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _Palette.mintSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'COD',
                  style: TextStyle(
                    color: _Palette.mintInk,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _Palette.cream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _Palette.creamBorder),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Expected Total COD',
                    style: TextStyle(
                      color: _Palette.inkVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  _money(expected),
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: InputDecoration(
              labelText: 'Amount Received from Customer',
              hintText: _money(expected),
              filled: true,
              fillColor: _Palette.surfaceLow,
              suffixIcon: received == null
                  ? null
                  : Icon(
                      valid ? Icons.check_circle_rounded : Icons.error_rounded,
                      color: valid ? _Palette.secondary : _Palette.error,
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _Palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _Palette.border),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (received != null)
            Text(
              valid
                  ? 'Valid'
                  : 'Below the ${_money(expected)} total — collect the full '
                        'amount.',
              style: TextStyle(
                color: valid ? _Palette.secondary : _Palette.error,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _Palette.surfaceLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _Palette.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.swap_horiz_rounded,
                  size: 18,
                  color: _Palette.secondary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Change to return',
                    style: TextStyle(
                      color: _Palette.inkVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  change == null ? '—' : _money(change),
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Proof of delivery ─────────────────────────────────────────────────────

  Widget _buildProofCard() {
    final gps = _gpsLatitude != null && _gpsLongitude != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.photo_camera_outlined,
                size: 18,
                color: _Palette.secondary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'PROOF OF DELIVERY (POD)',
                  style: TextStyle(
                    color: _Palette.secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _photo == null ? _Palette.cream : _Palette.mintSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _photo == null ? 'Required' : 'Ready',
                  style: TextStyle(
                    color: _photo == null
                        ? _Palette.warnInk
                        : _Palette.mintInk,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_photo == null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26),
              decoration: BoxDecoration(
                color: _Palette.surfaceLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _Palette.border),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.photo_camera_outlined,
                    color: _Palette.outline,
                    size: 30,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Take a photo of the parcel with the buyer',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _Palette.outline, fontSize: 12.5),
                  ),
                ],
              ),
            )
          else
            RepaintBoundary(
              key: _photoKey,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    Image.file(
                      File(_photo!.path),
                      width: double.infinity,
                      height: 210,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        height: 210,
                        color: _Palette.surfaceLow,
                        alignment: Alignment.center,
                        child: const Text(
                          'Photo preview unavailable',
                          style: TextStyle(color: _Palette.outline),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC001D10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${phTimeLabel(_capturedAt ?? DateTime.now())} · AWB ${_parcel.tracking}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (gps) ...[
                              const SizedBox(height: 2),
                              Text(
                                'GPS ${_gpsLatitude!.toStringAsFixed(5)}, '
                                '${_gpsLongitude!.toStringAsFixed(5)}',
                                style: const TextStyle(
                                  color: Color(0xCCFFFFFF),
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (_photo != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : _openCamera,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      foregroundColor: _Palette.ink,
                      side: const BorderSide(color: _Palette.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(
                      Icons.autorenew_rounded,
                      size: 18,
                      color: _Palette.secondary,
                    ),
                    label: const Text('Retake Photo'),
                  ),
                ),
              if (_photo != null) const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _openCamera,
                  style: FilledButton.styleFrom(
                    backgroundColor: _Palette.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(
                    Icons.photo_camera_outlined,
                    size: 18,
                  ),
                  label: const Text('Open Camera'),
                ),
              ),
            ],
          ),
          if (!gps) ...[
            const SizedBox(height: 8),
            const Text(
              'Location is off, so the photo stamp has no GPS point.',
              style: TextStyle(color: _Palette.outline, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  // ── Signature ─────────────────────────────────────────────────────────────

  Widget _buildSignatureCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.draw_outlined,
                size: 18,
                color: _Palette.secondary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'RECIPIENT SIGNATURE',
                  style: TextStyle(
                    color: _Palette.secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              TextButton(
                onPressed: _hasSignature ? _clearSignature : null,
                style: TextButton.styleFrom(
                  foregroundColor: _Palette.secondary,
                  minimumSize: const Size(0, 48),
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
                child: const Text('Clear & Re-sign'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _recipient,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Recipient name',
              hintText: 'Who received the parcel',
              isDense: true,
              filled: true,
              fillColor: _Palette.surfaceLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _Palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _Palette.border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          RepaintBoundary(
            key: _signatureKey,
            child: GestureDetector(
              onPanStart: (details) => _startStroke(details.localPosition),
              onPanUpdate: (details) => _extendStroke(details.localPosition),
              child: Container(
                height: 140,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _hasSignature ? _Palette.secondary : _Palette.border,
                    width: _hasSignature ? 1.4 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: Size.infinite,
                        painter: _SignaturePainter(strokes: _strokes),
                      ),
                      if (!_hasSignature)
                        const Center(
                          child: Text(
                            'Ask the recipient to sign here',
                            style: TextStyle(
                              color: _Palette.outline,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_signedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              _timeSigned,
              style: const TextStyle(
                color: _Palette.inkVariant,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Timeline ──────────────────────────────────────────────────────────────

  Widget _buildTimelineCard() {
    final steps = <(String, String, DateTime?, bool)>[
      (
        'Pick up from the seller',
        'Collected and sealed',
        _parcel.pickedUpAt,
        _parcel.pickedUpAt != null,
      ),
      (
        'Drop at the station hub',
        'Received and sorted',
        _parcel.atHubAt,
        _parcel.atHubAt != null,
      ),
      (
        'Out for delivery',
        'En route to the buyer',
        _parcel.outForDeliveryAt,
        _parcel.outForDeliveryAt != null,
      ),
      (
        'Delivered to the buyer',
        'Handover in progress',
        _parcel.completedAt,
        false,
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Delivery Progress',
            style: TextStyle(
              color: _Palette.ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < steps.length; index++)
            _TimelineRow(
              title: steps[index].$1,
              subtitle: steps[index].$2,
              time: steps[index].$3,
              done: steps[index].$4,
              active: index == steps.length - 1,
              last: index == steps.length - 1,
            ),
        ],
      ),
    );
  }

  // ── Sticky action ─────────────────────────────────────────────────────────

  Widget _buildBottomBar() {
    final problem = !_isCod || _amountComplete
        ? null
        : 'Amount received must cover ${_money(_expected!)}.';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _Palette.surface)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F143224),
            blurRadius: 20,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: _Palette.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: _Palette.error,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(
                height: 54,
                width: double.infinity,
                child: FilledButton(
                  onPressed: _canSubmit ? _submit : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: _Palette.secondary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _Palette.surface,
                    disabledForegroundColor: _Palette.outline,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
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
                      : const Text('Confirm Handover & Complete Delivery'),
                ),
              ),
              if (!_canSubmit && !_submitting)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    problem ??
                        'Add the amount, the photo and the signature to continue',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _Palette.outline,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _submitting || widget.onIssue == null
                        ? null
                        : widget.onIssue,
                    style: TextButton.styleFrom(
                      foregroundColor: _Palette.error,
                      minimumSize: const Size(0, 48),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.report_problem_outlined, size: 16),
                    label: const Text('Issue / Customer Refused'),
                  ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    onPressed: _submitting || widget.onReschedule == null
                        ? null
                        : widget.onReschedule,
                    style: TextButton.styleFrom(
                      foregroundColor: _Palette.inkVariant,
                      minimumSize: const Size(0, 48),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.event_repeat_rounded, size: 16),
                    label: const Text('Reschedule Attempt'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Delivered confirmation ────────────────────────────────────────────────

  Widget _buildDelivered() {
    final change = changeToReturn(_expected, _received);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(
                    color: _Palette.mintSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: _Palette.secondary,
                    size: 56,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Delivered',
                  style: TextStyle(
                    color: _Palette.forestDeep,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_parcel.tracking} was handed to ${_recipient.text.trim()}. '
                  'The buyer, the seller and your Station Hub now see it as '
                  'delivered.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _Palette.inkVariant,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
                if (change != null && change > 0) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _Palette.cream,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _Palette.creamBorder),
                    ),
                    child: Text(
                      'Change returned: ${_money(change)}',
                      style: const TextStyle(
                        color: _Palette.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _Palette.secondary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(27),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('Done'),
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

/// Draws the recipient's strokes on the signature pad.
class _SignaturePainter extends CustomPainter {
  _SignaturePainter({required this.strokes});

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF001D10)
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in strokes) {
      if (stroke.length < 2) {
        if (stroke.length == 1) {
          canvas.drawCircle(stroke.first, 1.3, paint..style = PaintingStyle.fill);
          paint.style = PaintingStyle.stroke;
        }
        continue;
      }

      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}

/// One row of the Phase 4 progress timeline.
class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.active,
    required this.last,
    this.time,
  });

  final String title;
  final String subtitle;
  final DateTime? time;
  final bool done;
  final bool active;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = done || active ? _Palette.secondary : _Palette.border;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: done ? _Palette.secondary : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2),
              ),
              child: done
                  ? const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: Colors.white,
                    )
                  : active
                  ? Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: _Palette.secondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            if (!last)
              Container(
                width: 2,
                height: 34,
                color: done ? _Palette.secondary : _Palette.border,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: done || active
                              ? _Palette.ink
                              : _Palette.outline,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (time != null)
                      Text(
                        phTimeLabel(time!),
                        style: const TextStyle(
                          color: _Palette.outline,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: _Palette.outline,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
