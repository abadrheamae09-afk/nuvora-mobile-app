import 'package:flutter/foundation.dart';

/// Contact helpers for the buyer cards: the number as the phone dialer needs
/// it, the message-app links, and the NUVORA delivery message itself.
///
/// Nothing here invents a value: every argument comes from the parcel the
/// Station Hub sent, and a helper returns null when it cannot build a real
/// link, so the screen can disable the action instead of guessing.

/// `₱1,250.00` — peso sign, thousands separators and two decimals.
String pesoLabel(double value) {
  final cents = (value.abs() * 100).round();
  final whole = (cents ~/ 100).toString();
  final grouped = StringBuffer();

  for (var index = 0; index < whole.length; index++) {
    if (index > 0 && (whole.length - index) % 3 == 0) grouped.write(',');
    grouped.write(whole[index]);
  }

  final remainder = (cents % 100).toString().padLeft(2, '0');
  return '₱${value < 0 ? '-' : ''}$grouped.$remainder';
}

/// The buyer's number in the form a dialer or message app expects.
///
/// Spaces, dashes, dots and brackets are removed. A Philippine `09xxxxxxxxx`
/// becomes `+639xxxxxxxxx`, and an already international `+63` number keeps its
/// leading plus. Returns null when what is left is not a usable number.
String? cleanPhoneNumber(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;

  if (trimmed.startsWith('+')) {
    return _usable(digits) ? '+$digits' : null;
  }

  if (digits.startsWith('63') && digits.length == 12) {
    return '+$digits';
  }

  if (digits.startsWith('09') && digits.length == 11) {
    // 0917 554 9821 → +639175549821
    return '+63${digits.substring(1)}';
  }

  if (digits.startsWith('9') && digits.length == 10) {
    return '+63$digits';
  }

  return _usable(digits) ? digits : null;
}

bool _usable(String digits) => digits.length >= 7 && digits.length <= 15;

/// `tel:+639175549821`, or null when there is no usable number.
Uri? buyerTelUri(String raw) {
  final number = cleanPhoneNumber(raw);
  if (number == null) return null;
  return Uri(scheme: 'tel', path: number);
}

/// Opens the message app with the number and message already in it.
///
/// iPhone takes the body after `&`, Android after `?`. The text is encoded as
/// one component so its line breaks and emoji reach the app intact.
Uri? buyerSmsUri({
  required String rawNumber,
  required String message,
  bool? applePlatform,
}) {
  final number = cleanPhoneNumber(rawNumber);
  if (number == null) return null;

  final apple = applePlatform ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);
  final body = Uri.encodeComponent(message);
  final separator = apple ? '&' : '?';

  return Uri.parse('sms:$number${separator}body=$body');
}

/// The short note the rider reviews before texting the seller in Phase 1.
///
/// It names the real tracking number and the signed-in rider, and says what
/// the rider is about to do.
String sellerPickupMessage({
  required String trackingNumber,
  required String riderName,
}) =>
    'Hi! This is $riderName, your NUVORA rider. I\'m on my way to pick up '
    'this parcel ($trackingNumber). Please have it sealed and ready. Thank you!'
    '\n- NUVORA';

/// The exact NUVORA message the rider reviews before sending.
///
/// [trackingNumber] is the number on the screen, [riderName] the signed-in
/// rider as stored, and [codAmount] the cash due on the parcel. A prepaid
/// parcel swaps the COD lines for the paid-online ones.
String outForDeliveryMessage({
  required String trackingNumber,
  required String riderName,
  required bool isCod,
  double? codAmount,
}) {
  final paymentLine = isCod
      ? 'COD Amount: ${pesoLabel(codAmount ?? 0)}'
      : 'Payment: Already paid online';
  final payInstruction = isCod
      ? 'You may pay in cash or through online payment when your rider arrives.'
      : 'No payment is needed upon delivery.';

  return 'NUVORA DELIVERY UPDATE! 📦\n'
      'Your NUVORA order is out for delivery!\n'
      'Tracking Number: $trackingNumber\n'
      'Delivery Rider: $riderName\n'
      '$paymentLine\n'
      '$payInstruction\n'
      'Please be reminded that a photo proof of delivery is required to confirm '
      'successful delivery of your order.\n'
      'Thank you for shopping with NUVORA! 💚\n'
      'We appreciate your trust in us. Have a wonderful day and enjoy your '
      'purchase!';
}
