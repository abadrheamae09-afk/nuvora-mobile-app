import 'package:flutter/material.dart';

import '../../core/data/buyer_contact.dart';
import '../../core/data/delivery_handover.dart';
import '../../core/data/delivery_time.dart';

const _forest = Color(0xFF143224);
const _forestEnd = Color(0xFF0B2619);
const _secondary = Color(0xFF006C49);
const _mintInk = Color(0xFF005236);
const _mintSoft = Color(0xFFDDF4E6);
const _background = Color(0xFFF3FCF5);
const _surfaceLow = Color(0xFFEDF6EF);
const _border = Color(0xFFDCE5DE);
const _cream = Color(0xFFFBF8EF);
const _creamBorder = Color(0xFFEDE6D2);
const _ink = Color(0xFF151D19);
const _inkVariant = Color(0xFF424844);
const _outline = Color(0xFF727973);
const _onForestMuted = Color(0xFF9DB9A9);

/// The read-only record of one delivered parcel.
///
/// Nothing here can be edited: the rider only reads the timeline, the proof
/// photo, the signature and the cash that was counted at the door. The buyer's
/// phone number is never part of this screen.
class DeliveredSummaryScreen extends StatefulWidget {
  const DeliveredSummaryScreen({super.key, required this.deliveryId});

  final int deliveryId;

  @override
  State<DeliveredSummaryScreen> createState() => _DeliveredSummaryScreenState();
}

class _DeliveredSummaryScreenState extends State<DeliveredSummaryScreen> {
  DeliveredSummary? _summary;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });

    final summary = await DeliveryFlowStore.instance.summary(widget.deliveryId);
    if (!mounted) return;

    setState(() {
      _summary = summary;
      _loading = false;
      _failed = summary == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: _secondary),
                  )
                : _failed
                ? _buildError()
                : _buildBody(_summary!),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final topInset = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(32),
          bottomRight: Radius.circular(32),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_forest, _forestEnd],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Semantics(
                  button: true,
                  label: 'Back',
                  child: Material(
                    color: Colors.white.withAlpha(26),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _mintSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Delivered',
                    style: TextStyle(
                      color: _mintInk,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _summary?.tracking.trim().isNotEmpty == true
                  ? 'AWB #${_summary!.tracking}'
                  : 'DELIVERY RECORD',
              style: const TextStyle(
                color: _onForestMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Delivery Summary',
              style: TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Read-only record of the handover',
              style: TextStyle(
                color: Color(0xFFADCEBA),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: _outline, size: 34),
            const SizedBox(height: 10),
            const Text(
              'Could not load this delivery',
              style: TextStyle(
                color: _ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _outline, fontSize: 13),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _load,
              style: FilledButton.styleFrom(
                backgroundColor: _secondary,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(DeliveredSummary summary) {
    final cash = summary.codCollected ?? summary.amountReceived;

    return RefreshIndicator(
      color: _secondary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (summary.product.isNotEmpty)
                  Text(
                    summary.product,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                if (summary.buyer.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Received by ${summary.recipientName.isEmpty ? summary.buyer : summary.recipientName}',
                    style: const TextStyle(
                      color: _inkVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (summary.deliveredAt != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.event_available_outlined,
                        size: 16,
                        color: _secondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Delivered ${phTimeLabel(summary.deliveredAt!)}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _cream,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _creamBorder),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'COD collected',
                          style: TextStyle(
                            color: _inkVariant,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        cash == null
                            ? (summary.isCod ? '—' : 'Prepaid')
                            : pesoLabel(cash),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PROOF PHOTO',
                  style: TextStyle(
                    color: _secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 8),
                _remoteImage(
                  summary.photoUrl,
                  'The proof-of-delivery photo is not available.',
                  height: 200,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RECIPIENT SIGNATURE',
                  style: TextStyle(
                    color: _secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                if (summary.capturedAt != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Signed ${phTimeLabel(summary.capturedAt!)}',
                    style: const TextStyle(
                      color: _outline,
                      fontSize: 11.5,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: _remoteImage(
                    summary.signatureUrl,
                    'The signature is not available.',
                    height: 130,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
            ),
          ),
          if (summary.events.isNotEmpty) ...[
            const SizedBox(height: 14),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DELIVERY PROGRESS',
                    style: TextStyle(
                      color: _secondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final event in summary.events)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 15,
                            color: _secondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              event.status,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (event.at != null)
                            Text(
                              phTimeLabel(event.at!),
                              style: const TextStyle(
                                color: _outline,
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Text(
            'This record cannot be edited.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _outline, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
    ),
    child: child,
  );

  Widget _remoteImage(
    String? url,
    String missing, {
    required double height,
    BoxFit fit = BoxFit.cover,
  }) {
    if (url == null || url.isEmpty) {
      return Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _surfaceLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            missing,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _outline, fontSize: 12),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        height: height,
        width: double.infinity,
        fit: fit,
        errorBuilder: (_, _, _) => Container(
          height: height,
          alignment: Alignment.center,
          color: _surfaceLow,
          child: Text(
            missing,
            style: const TextStyle(color: _outline, fontSize: 12),
          ),
        ),
      ),
    );
  }
}
