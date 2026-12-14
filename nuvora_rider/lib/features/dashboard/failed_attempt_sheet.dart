import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/rider_api.dart';
import '../../core/data/delivery_attempts.dart';
import '../../core/data/rider_work.dart';
import '../../core/maps/live_location.dart';
import '../../core/maps/place_geocoder.dart';
import '../../core/maps/route_plan.dart';
import 'delivery_attempt_widgets.dart';

/// What the checklist collected, ready to become an attempt.
class FailedAttemptDraft {
  const FailedAttemptDraft({
    required this.number,
    required this.at,
    required this.reason,
    this.note = '',
    this.photoPath = '',
    this.latitude,
    this.longitude,
    this.arrived = false,
    this.called = false,
    this.messaged = false,
    this.waited = false,
    this.waitedSeconds = 0,
  });

  final int number;
  final DateTime at;
  final String reason;
  final String note;
  final String photoPath;
  final double? latitude;
  final double? longitude;
  final bool arrived;
  final bool called;
  final bool messaged;
  final bool waited;
  final int waitedSeconds;

  bool get refused => reason == DeliveryAttemptRules.refusedByBuyer;
}

/// What happened after the attempt reached the Station Hub.
class AttemptSubmitResult {
  const AttemptSubmitResult({
    required this.attemptNumber,
    required this.message,
    this.locked = false,
    this.returnedToSeller = false,
  });

  final int attemptNumber;
  final String message;
  final bool locked;
  final bool returnedToSeller;
}

/// The failed-attempt checklist.
///
/// The "Submit failed attempt" button stays disabled until every item is
/// ticked, the 5-minute wait has finished and a reason is chosen. The sheet
/// owns the submit call, so a lost connection leaves the checklist and the
/// photo exactly as they were and offers a Retry.
class FailedAttemptSheet extends StatefulWidget {
  const FailedAttemptSheet({
    super.key,
    required this.parcel,
    required this.attemptNumber,
    required this.onSubmit,
  });

  final RiderParcel parcel;
  final int attemptNumber;
  final Future<AttemptSubmitResult> Function(FailedAttemptDraft draft) onSubmit;

  @override
  State<FailedAttemptSheet> createState() => _FailedAttemptSheetState();
}

class _FailedAttemptSheetState extends State<FailedAttemptSheet> {
  final _note = TextEditingController();

  bool _arrived = false;
  bool _arrivedByGps = false;
  bool _locating = true;
  String _arrivalDetail = 'Checking your GPS position…';
  String? _locationProblem;
  bool _locationBlocked = false;
  double? _latitude;
  double? _longitude;

  bool _called = false;
  bool _messaged = false;

  int _secondsLeft = DeliveryAttemptRules.minimumWait.inSeconds;
  bool _waited = false;
  Timer? _timer;

  String _photoPath = '';
  String? _photoProblem;
  bool _cameraDenied = false;

  String? _reason;
  bool _submitting = false;
  String? _error;

  bool get _hasPhoto => _photoPath.isNotEmpty;

  bool get _checklistDone =>
      _arrived && _called && _messaged && _waited && _hasPhoto;

  bool get _canSubmit =>
      _checklistDone && _reason != null && !_submitting;

  bool get _hasBuyerPhone =>
      widget.parcel.contact.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _startWaitTimer();
    unawaited(_checkArrival());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _note.dispose();
    super.dispose();
  }

  // ── 5-minute wait ─────────────────────────────────────────────────────────

  void _startWaitTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() {
          _secondsLeft = 0;
          _waited = true;
        });
        return;
      }
      setState(() => _secondsLeft -= 1);
    });
  }

  String get _countdown {
    final minutes = _secondsLeft ~/ 60;
    final seconds = _secondsLeft % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  // ── Arrival check ─────────────────────────────────────────────────────────

  /// Auto-ticks "Arrived" when the rider is within the arrival radius of the
  /// buyer pin, and always leaves the manual confirm available when GPS is off
  /// or the address cannot be placed on the map.
  Future<void> _checkArrival() async {
    if (mounted) {
      setState(() {
        _locating = true;
        _locationProblem = null;
        _locationBlocked = false;
      });
    }

    final state = await RiderLocationService.instance.current();
    if (!mounted) return;

    if (state.point == null) {
      setState(() {
        _locating = false;
        _locationProblem = state.message.isEmpty
            ? 'Your location is not available right now. Confirm that you are '
                  'at the delivery address.'
            : state.message;
        _locationBlocked =
            state.status == RiderLocationStatus.permissionDeniedForever;
      });
      return;
    }

    final point = state.point!;
    final destination = buyerDestination(widget.parcel);
    final target = destination.trimmedAddress.isEmpty
        ? null
        : await PlaceGeocoder.instance.resolve(destination);
    if (!mounted) return;

    setState(() {
      _locating = false;
      _latitude = point.latitude;
      _longitude = point.longitude;
    });

    if (target == null) {
      setState(() {
        _arrivalDetail =
            'This order has no address that can be placed on the map. '
            'Confirm that you are at the delivery address.';
      });
      return;
    }

    const distance = Distance();
    final meters = distance.as(LengthUnit.Meter, target, point);
    final rounded = meters.round();

    setState(() {
      if (meters <= DeliveryAttemptRules.arrivalRadiusMeters) {
        _arrived = true;
        _arrivedByGps = true;
        _arrivalDetail = 'GPS confirmed you are $rounded m from the address.';
      } else {
        _arrivalDetail =
            'GPS puts you $rounded m from the address. Confirm manually if you '
            'are at the door.';
      }
    });
  }

  // ── Buyer contact ─────────────────────────────────────────────────────────

  Future<void> _callBuyer() async {
    if (!_hasBuyerPhone) {
      _snack('This order has no buyer phone number.');
      return;
    }
    final uri = Uri(scheme: 'tel', path: widget.parcel.contact.split(',').first.trim());
    try {
      final opened = await launchUrl(uri);
      if (!mounted) return;
      if (opened) {
        setState(() => _called = true);
      } else {
        _snack('Could not open the phone app.');
      }
    } catch (_) {
      if (mounted) _snack('Could not open the phone app.');
    }
  }

  Future<void> _messageBuyer() async {
    if (!_hasBuyerPhone) {
      _snack('This order has no buyer phone number.');
      return;
    }
    final number = widget.parcel.contact.split(',').first.trim();
    final uri = Uri(scheme: 'sms', path: number);
    try {
      final opened = await launchUrl(uri);
      if (!mounted) return;
      if (opened) {
        setState(() => _messaged = true);
      } else {
        _snack('Could not open the messaging app.');
      }
    } catch (_) {
      if (mounted) _snack('Could not open the messaging app.');
    }
  }

  // ── Photo of the door / house number ──────────────────────────────────────

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() {
      _photoProblem = null;
      _cameraDenied = false;
    });

    try {
      final captured = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (captured == null || !mounted) return;

      final saved = await DeliveryAttemptStore.instance.persistPhoto(
        sourcePath: captured.path,
        parcel: widget.parcel,
      );
      if (!mounted) return;
      setState(() {
        _photoPath = saved;
        _photoProblem = null;
      });
    } catch (_) {
      if (!mounted) return;

      var denied = false;
      try {
        final status = await Permission.camera.status;
        denied = status.isPermanentlyDenied || status.isDenied;
      } catch (_) {
        denied = true;
      }

      if (!mounted) return;
      setState(() {
        _cameraDenied = denied;
        _photoProblem = source == ImageSource.camera
            ? 'The camera could not be opened. Allow camera access for Nuvora '
                  'Rider.'
            : 'The gallery could not be opened. Allow photo access for Nuvora '
                  'Rider.';
      });
    }
  }

  Future<void> _openAppSettings() async {
    try {
      await openAppSettings();
    } catch (_) {
      if (mounted) _snack('Open your phone settings and allow access manually.');
    }
  }

  // ── Submit ────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    // A double tap must never create two attempts.
    if (_submitting || !_canSubmit) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final draft = FailedAttemptDraft(
      number: widget.attemptNumber,
      at: DateTime.now(),
      reason: _reason!,
      note: _note.text.trim(),
      photoPath: _photoPath,
      latitude: _latitude,
      longitude: _longitude,
      arrived: _arrived,
      called: _called,
      messaged: _messaged,
      waited: _waited,
      waitedSeconds:
          DeliveryAttemptRules.minimumWait.inSeconds - _secondsLeft,
    );

    try {
      final result = await widget.onSubmit(draft);
      if (!mounted) return;
      Navigator.pop(context, result);
    } on RiderApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.statusCode == 401
            ? 'Your session expired. Sign in again to save this attempt.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'No internet connection, so this attempt was not saved. Your '
            'checklist and photo are still here — tap Retry.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Design ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.height * 0.9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    4,
                    18,
                    8 + (landscape ? 8 : 0),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.parcel.contact.trim().isEmpty ||
                          widget.parcel.address.trim().isEmpty)
                        _buildMissingData(),
                      _sectionLabel('Before you submit'),
                      _buildArrival(),
                      const SizedBox(height: 8),
                      _ChecklistTile(
                        icon: Icons.call_outlined,
                        title: 'Called the buyer at least once',
                        subtitle: _hasBuyerPhone
                            ? widget.parcel.contact
                            : 'No phone number on this order',
                        checked: _called,
                        actionLabel: _called ? 'Called' : 'Call buyer',
                        onAction: _hasBuyerPhone ? _callBuyer : null,
                      ),
                      const SizedBox(height: 8),
                      _ChecklistTile(
                        icon: Icons.sms_outlined,
                        title: 'Messaged the buyer',
                        subtitle: _hasBuyerPhone
                            ? 'Send an SMS so there is a record of the visit'
                            : 'No phone number on this order',
                        checked: _messaged,
                        actionLabel: _messaged ? 'Messaged' : 'Message buyer',
                        onAction: _hasBuyerPhone ? _messageBuyer : null,
                      ),
                      const SizedBox(height: 8),
                      _buildWait(),
                      const SizedBox(height: 8),
                      _buildPhoto(),
                      const SizedBox(height: 18),
                      _sectionLabel('What happened?'),
                      const Text(
                        'Pick one reason for this failed attempt.',
                        style: TextStyle(
                          color: AttemptPalette.outline,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildReasons(),
                      const SizedBox(height: 16),
                      _sectionLabel('Note (optional)'),
                      TextField(
                        controller: _note,
                        minLines: 2,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Anything the Station Hub should know',
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: AttemptPalette.surface.withAlpha(90),
                          contentPadding: const EdgeInsets.all(14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AttemptPalette.border,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AttemptPalette.border,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AttemptPalette.secondary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        _buildError(),
                      ],
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
              _buildFooter(viewInsets),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 6),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AttemptPalette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AttemptPalette.errorBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.report_problem_outlined,
                  color: AttemptPalette.error,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.attemptNumber >= DeliveryAttemptState.max
                          ? 'Final attempt failed'
                          : 'Attempt ${widget.attemptNumber} of '
                                '${DeliveryAttemptState.max}',
                      style: const TextStyle(
                        color: AttemptPalette.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.parcel.tracking,
                      style: const TextStyle(
                        color: AttemptPalette.outline,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: _submitting ? null : () => Navigator.pop(context),
                icon: const Icon(
                  Icons.close_rounded,
                  color: AttemptPalette.outline,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMissingData() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AttemptPalette.warnBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AttemptPalette.warnBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 17,
            color: AttemptPalette.warnInk,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.parcel.contact.trim().isEmpty &&
                      widget.parcel.address.trim().isEmpty
                  ? 'This order has no buyer phone number or address. You can '
                        'still complete the checklist manually.'
                  : widget.parcel.contact.trim().isEmpty
                  ? 'This order has no buyer phone number, so the call and '
                        'message steps cannot be recorded.'
                  : 'This order has no buyer address, so arrival can only be '
                        'confirmed manually.',
              style: const TextStyle(
                color: AttemptPalette.warnInk,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6, top: 4),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AttemptPalette.outline,
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.7,
      ),
    ),
  );

  Widget _buildArrival() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _arrived ? const Color(0xFFE9F9F0) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _arrived ? const Color(0xFF9CE7BF) : AttemptPalette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _arrived
                    ? Icons.check_circle_rounded
                    : Icons.location_on_outlined,
                color: _arrived
                    ? AttemptPalette.secondary
                    : AttemptPalette.outline,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Arrived at the delivery address',
                      style: TextStyle(
                        color: AttemptPalette.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _locating ? 'Checking your GPS position…' : _arrivalDetail,
                      style: const TextStyle(
                        color: AttemptPalette.outline,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                    if (_locationProblem != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _locationProblem!,
                        style: const TextStyle(
                          color: AttemptPalette.warnInk,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_locating)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AttemptPalette.secondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (!_arrived)
                TextButton.icon(
                  onPressed: () => setState(() {
                    _arrived = true;
                    _arrivedByGps = false;
                  }),
                  style: TextButton.styleFrom(
                    foregroundColor: AttemptPalette.secondary,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.place_outlined, size: 16),
                  label: const Text('Confirm I am at the address'),
                ),
              if (_arrived && !_arrivedByGps)
                TextButton.icon(
                  onPressed: () => setState(() => _arrived = false),
                  style: TextButton.styleFrom(
                    foregroundColor: AttemptPalette.outline,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  icon: const Icon(Icons.undo_rounded, size: 15),
                  label: const Text('Undo'),
                ),
              if (!_locating)
                TextButton.icon(
                  onPressed: _checkArrival,
                  style: TextButton.styleFrom(
                    foregroundColor: AttemptPalette.secondary,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: const Text('Check GPS again'),
                ),
              if (_locationBlocked)
                TextButton.icon(
                  onPressed: _openAppSettings,
                  style: TextButton.styleFrom(
                    foregroundColor: AttemptPalette.warnInk,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  icon: const Icon(Icons.settings_rounded, size: 15),
                  label: const Text('Open settings'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWait() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _waited ? const Color(0xFFE9F9F0) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _waited ? const Color(0xFF9CE7BF) : AttemptPalette.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            _waited ? Icons.check_circle_rounded : Icons.timer_outlined,
            color: _waited ? AttemptPalette.secondary : AttemptPalette.outline,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _waited
                      ? 'Waited at the location'
                      : 'Wait at least 5 minutes at the location',
                  style: const TextStyle(
                    color: AttemptPalette.ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _waited
                      ? 'The minimum wait is complete.'
                      : 'Time left: $_countdown',
                  style: TextStyle(
                    color: _waited
                        ? AttemptPalette.secondary
                        : AttemptPalette.outline,
                    fontSize: 11.5,
                    fontWeight: _waited ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoto() {
    final photo = _hasPhoto ? File(_photoPath) : null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _hasPhoto ? const Color(0xFFE9F9F0) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _hasPhoto ? const Color(0xFF9CE7BF) : AttemptPalette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _hasPhoto
                    ? Icons.check_circle_rounded
                    : Icons.photo_camera_outlined,
                color: _hasPhoto
                    ? AttemptPalette.secondary
                    : AttemptPalette.outline,
                size: 20,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Photo of the door or house number',
                  style: TextStyle(
                    color: AttemptPalette.ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (photo != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    Image.file(
                      photo,
                      width: double.infinity,
                      height: 140,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        height: 140,
                        color: AttemptPalette.surface,
                        alignment: Alignment.center,
                        child: const Text(
                          'Photo saved on this device',
                          style: TextStyle(
                            color: AttemptPalette.outline,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Material(
                        color: Colors.black54,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          tooltip: 'Remove photo',
                          iconSize: 16,
                          onPressed: () => setState(() => _photoPath = ''),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_photoProblem != null) ...[
            const SizedBox(height: 8),
            Text(
              _photoProblem!,
              style: const TextStyle(
                color: AttemptPalette.error,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            if (_cameraDenied)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openAppSettings,
                  style: TextButton.styleFrom(
                    foregroundColor: AttemptPalette.error,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.settings_rounded, size: 15),
                  label: const Text('Open settings'),
                ),
              ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickPhoto(ImageSource.camera),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AttemptPalette.ink,
                    backgroundColor: AttemptPalette.surface.withAlpha(90),
                    side: const BorderSide(color: AttemptPalette.border),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.photo_camera_outlined, size: 17),
                  label: Text(_hasPhoto ? 'Retake photo' : 'Take photo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickPhoto(ImageSource.gallery),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AttemptPalette.ink,
                    side: const BorderSide(color: AttemptPalette.border),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: const Text('Choose photo'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReasons() {
    return Column(
      children: [
        for (final reason in DeliveryAttemptRules.reasons)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: _reason == reason
                  ? AttemptPalette.secondary.withAlpha(18)
                  : Colors.white,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => _reason = reason),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _reason == reason
                          ? AttemptPalette.secondary
                          : AttemptPalette.border,
                      width: _reason == reason ? 1.3 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        reason == DeliveryAttemptRules.refusedByBuyer
                            ? Icons.block_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 18,
                        color: _reason == reason
                            ? AttemptPalette.secondary
                            : AttemptPalette.outline,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          reason,
                          style: TextStyle(
                            color: AttemptPalette.ink,
                            fontSize: 13,
                            fontWeight: _reason == reason
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (_reason == reason)
                        const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: AttemptPalette.secondary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AttemptPalette.errorBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AttemptPalette.error.withAlpha(80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                size: 17,
                color: AttemptPalette.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AttemptPalette.error,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _submitting ? null : _submit,
              style: TextButton.styleFrom(
                foregroundColor: AttemptPalette.error,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(EdgeInsets viewInsets) {
    final reason = _reason;
    final refusal = reason == DeliveryAttemptRules.refusedByBuyer;

    return Container(
      padding: EdgeInsets.fromLTRB(
        18,
        10,
        18,
        12 + (viewInsets.bottom > 0 ? 0 : 0),
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AttemptPalette.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_checklistDone)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 15,
                    color: AttemptPalette.outline,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _missingItems(),
                      style: const TextStyle(
                        color: AttemptPalette.outline,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _canSubmit ? _submit : null,
              style: FilledButton.styleFrom(
                backgroundColor: refusal
                    ? AttemptPalette.error
                    : AttemptPalette.secondary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AttemptPalette.surface,
                disabledForegroundColor: AttemptPalette.outline,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      refusal
                          ? Icons.assignment_return_outlined
                          : Icons.send_rounded,
                      size: 18,
                    ),
              label: Text(
                _submitting
                    ? 'Submitting attempt…'
                    : refusal
                    ? 'Submit refused attempt'
                    : 'Submit failed attempt',
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _missingItems() {
    final missing = <String>[
      if (!_arrived) 'arrival',
      if (!_called) 'call',
      if (!_messaged) 'message',
      if (!_waited) '5-minute wait ($_countdown left)',
      if (!_hasPhoto) 'photo',
      if (_reason == null) 'reason',
    ];
    if (missing.isEmpty) return '';
    return 'Still needed: ${missing.join(', ')}.';
  }
}

/// One tappable checklist row with its own action button.
class _ChecklistTile extends StatelessWidget {
  const _ChecklistTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.checked,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool checked;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: checked ? const Color(0xFFE9F9F0) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: checked ? const Color(0xFF9CE7BF) : AttemptPalette.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            checked ? Icons.check_circle_rounded : icon,
            color: checked ? AttemptPalette.secondary : AttemptPalette.outline,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AttemptPalette.ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AttemptPalette.outline,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: AttemptPalette.secondary,
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
