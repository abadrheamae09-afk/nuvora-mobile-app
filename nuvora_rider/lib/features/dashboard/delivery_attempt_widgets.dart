import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/data/delivery_attempts.dart';
import '../../theme/app_colors.dart';

/// Shared look for everything the app shows about delivery attempts.
class AttemptPalette {
  static const forest = Color(0xFF143224);
  static const secondary = Color(0xFF006C49);
  static const mint = Color(0xFF6FFBBE);
  static const border = Color(0xFFDCE5DE);
  static const surface = Color(0xFFE7F0E9);
  static const ink = Color(0xFF151D19);
  static const inkVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const warnBg = Color(0xFFFFF6E0);
  static const warnBorder = Color(0xFFF3E1B0);
  static const warnInk = Color(0xFF8A5A00);
  static const error = Color(0xFFBA1A1A);
  static const errorBg = Color(0xFFFFDAD6);
}

/// `Attempt 1 of 3` with three progress dots, filled for the attempts used.
///
/// A parcel that was never attempted reads `Not yet attempted` with three
/// empty dots, and a delivered parcel reads `Delivered on attempt 2`.
class AttemptProgress extends StatelessWidget {
  const AttemptProgress({
    super.key,
    required this.state,
    this.onDark = false,
    this.compact = false,
  });

  final DeliveryAttemptState state;

  /// For the deep-forest header, where the text sits on the dark gradient.
  final bool onDark;

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final labelColor = onDark
        ? Colors.white
        : (state.locked ? AttemptPalette.error : AttemptPalette.ink);
    final muted = onDark ? const Color(0xFF9DB9A9) : AttemptPalette.outline;

    return Semantics(
      label:
          '${state.progressLabel}. ${state.used} of '
          '${DeliveryAttemptState.max} attempts used.',
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            state.progressLabel,
            style: TextStyle(
              color: labelColor,
              fontSize: compact ? 11.5 : 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          _AttemptDots(state: state, onDark: onDark, compact: compact),
          if (!compact && state.used > 0 && !state.delivered)
            Text(
              '${state.used}/${DeliveryAttemptState.max} used',
              style: TextStyle(color: muted, fontSize: 11.5),
            ),
        ],
      ),
    );
  }
}

class _AttemptDots extends StatelessWidget {
  const _AttemptDots({
    required this.state,
    required this.onDark,
    required this.compact,
  });

  final DeliveryAttemptState state;
  final bool onDark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 7.0 : 9.0;
    final filledColor = state.delivered
        ? (onDark ? AttemptPalette.mint : AttemptPalette.secondary)
        : (state.locked
              ? AttemptPalette.error
              : (onDark ? AttemptPalette.mint : AttemptPalette.secondary));
    final emptyColor = onDark
        ? Colors.white.withAlpha(60)
        : AttemptPalette.border;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < DeliveryAttemptState.max; index++)
          Padding(
            padding: EdgeInsets.only(right: index == DeliveryAttemptState.max - 1 ? 0 : 3),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: index < state.used ? filledColor : emptyColor,
                border: Border.all(
                  color: index < state.used
                      ? filledColor
                      : (onDark
                            ? Colors.white.withAlpha(70)
                            : AttemptPalette.border),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The attempts card on the order details screen: progress, the next attempt,
/// and the final-attempt warning.
class AttemptProgressCard extends StatelessWidget {
  const AttemptProgressCard({super.key, required this.state});

  final DeliveryAttemptState state;

  @override
  Widget build(BuildContext context) {
    final next = state.nextAttemptDate;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: state.locked ? AttemptPalette.errorBg : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: state.locked
              ? AttemptPalette.error.withAlpha(90)
              : AttemptPalette.border,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A143224),
            blurRadius: 16,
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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: state.locked
                      ? AttemptPalette.error.withAlpha(26)
                      : AttemptPalette.secondary.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  state.locked
                      ? Icons.assignment_return_outlined
                      : Icons.local_shipping_outlined,
                  color: state.locked
                      ? AttemptPalette.error
                      : AttemptPalette.secondary,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Delivery attempts',
                      style: TextStyle(
                        color: AttemptPalette.ink,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AttemptProgress(state: state),
                  ],
                ),
              ),
            ],
          ),
          if (state.notAttempted) ...[
            const SizedBox(height: 10),
            const Text(
              'This parcel has not been attempted yet. You have 3 attempts to '
              'hand it to the buyer.',
              style: TextStyle(
                color: AttemptPalette.inkVariant,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
          if (state.attemptedToday && !state.locked) ...[
            const SizedBox(height: 10),
            _NextAttemptLine(
              text:
                  'Today\'s attempt is already logged. The next attempt is '
                  '${next == null ? 'tomorrow' : phDateLabel(next)}.',
            ),
          ] else if (state.used > 0 && state.used < DeliveryAttemptState.max) ...[
            const SizedBox(height: 10),
            _NextAttemptLine(
              text:
                  'Next attempt: '
                  '${next == null ? 'tomorrow' : phDateLabel(next)}.',
            ),
          ],
          if (state.isFinalAttempt) ...[
            const SizedBox(height: 12),
            const FinalAttemptBanner(),
          ],
          if (state.locked) ...[
            const SizedBox(height: 10),
            Text(
              state.blockedMessage ??
                  'No further attempts are possible for this parcel.',
              style: const TextStyle(
                color: AttemptPalette.error,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NextAttemptLine extends StatelessWidget {
  const _NextAttemptLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.event_available_outlined,
          size: 15,
          color: AttemptPalette.secondary,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AttemptPalette.inkVariant,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// The warning shown before the 3rd and last attempt.
class FinalAttemptBanner extends StatelessWidget {
  const FinalAttemptBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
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
            Icons.warning_amber_rounded,
            size: 18,
            color: AttemptPalette.warnInk,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Final attempt. If delivery fails, this parcel will be returned '
              'to the seller.',
              style: const TextStyle(
                color: AttemptPalette.warnInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The attempt history on the order details screen: number, date, time, reason
/// and the photo taken at the door.
class AttemptHistorySection extends StatelessWidget {
  const AttemptHistorySection({super.key, required this.state});

  final DeliveryAttemptState state;

  @override
  Widget build(BuildContext context) {
    if (state.records.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Attempt history',
              style: TextStyle(
                color: AttemptPalette.ink,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${state.records.length} of ${DeliveryAttemptState.max}',
              style: const TextStyle(
                color: AttemptPalette.outline,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AttemptPalette.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A143224),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              for (var index = 0; index < state.records.length; index++) ...[
                if (index > 0) const Divider(height: 20, color: AttemptPalette.surface),
                AttemptHistoryRow(record: state.records[index]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One attempt row, reused by the history and the result card.
class AttemptHistoryRow extends StatelessWidget {
  const AttemptHistoryRow({super.key, required this.record});

  final DeliveryAttemptRecord record;

  @override
  Widget build(BuildContext context) {
    final photo = record.photoPath.isEmpty ? null : File(record.photoPath);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (photo != null && photo.existsSync())
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              photo,
              width: 54,
              height: 54,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const _PhotoFallback(),
            ),
          )
        else
          const _PhotoFallback(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Attempt ${record.number}',
                      style: const TextStyle(
                        color: AttemptPalette.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (record.isRefusal)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AttemptPalette.errorBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Refused',
                        style: TextStyle(
                          color: AttemptPalette.error,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                record.dateLabel,
                style: const TextStyle(
                  color: AttemptPalette.outline,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                record.reason.isEmpty ? 'No reason saved' : record.reason,
                style: const TextStyle(
                  color: AttemptPalette.inkVariant,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
              if (record.note.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  record.note,
                  style: const TextStyle(
                    color: AttemptPalette.outline,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ],
              if (record.latitude != null && record.longitude != null) ...[
                const SizedBox(height: 3),
                Text(
                  'GPS saved: ${record.latitude!.toStringAsFixed(5)}, '
                  '${record.longitude!.toStringAsFixed(5)}',
                  style: const TextStyle(
                    color: AttemptPalette.outline,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PhotoFallback extends StatelessWidget {
  const _PhotoFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: AttemptPalette.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(
        Icons.image_not_supported_outlined,
        color: AttemptPalette.outline,
        size: 20,
      ),
    );
  }
}

/// The final result after the last failed attempt: return to seller, with the
/// three attempt records and a button for the rider to hand the parcel back.
class AttemptResultCard extends StatelessWidget {
  const AttemptResultCard({
    super.key,
    required this.state,
    required this.onMarkReturned,
    this.busy = false,
  });

  final DeliveryAttemptState state;
  final VoidCallback? onMarkReturned;
  final bool busy;

  String get title {
    if (state.returnedToSeller) return 'Returned to seller';
    if (state.refused) return 'Refused by buyer - Return to Seller';
    return 'Delivery failed after ${state.used} attempts - Return to Seller';
  }

  @override
  Widget build(BuildContext context) {
    final locked = state.locked;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AttemptPalette.error.withAlpha(110), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14143224),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: AttemptPalette.errorBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.assignment_return_outlined,
                  color: AttemptPalette.error,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AttemptPalette.error,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      state.returnedToSeller
                          ? 'The parcel is on its way back to the seller. No '
                                'further delivery attempts can be made.'
                          : 'All attempts are used for this parcel. Hand the '
                                'parcel back to your Station Hub for the '
                                'seller.',
                      style: const TextStyle(
                        color: AttemptPalette.inkVariant,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (state.records.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'All attempts',
              style: TextStyle(
                color: AttemptPalette.ink,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 8),
            for (var index = 0; index < state.records.length; index++) ...[
              if (index > 0) const Divider(height: 18, color: AttemptPalette.surface),
              AttemptHistoryRow(record: state.records[index]),
            ],
          ],
          const SizedBox(height: 16),
          if (state.returnedToSeller)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFE9F9F0),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF9CE7BF)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: AttemptPalette.secondary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Marked as returned to seller.',
                      style: TextStyle(
                        color: AttemptPalette.secondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: locked && !busy ? onMarkReturned : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AttemptPalette.secondary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AttemptPalette.surface,
                  disabledForegroundColor: AttemptPalette.outline,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.inventory_2_outlined, size: 18),
                label: Text(
                  busy ? 'Saving…' : 'Mark as returned to seller',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small helper used by screens that only have the locked result to show.
class AttemptLockedNotice extends StatelessWidget {
  const AttemptLockedNotice({super.key, required this.state});

  final DeliveryAttemptState state;

  @override
  Widget build(BuildContext context) {
    final message = state.blockedMessage;
    if (message == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.mintSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline_rounded, size: 17, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
