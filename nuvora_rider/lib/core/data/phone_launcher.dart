import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'buyer_contact.dart';

/// Opens the buyer's call and message actions in the phone's own apps.
///
/// On Android the number goes to the **default** dialer and the **default**
/// message app, so the rider never has to pick an app from a chooser. iPhone
/// and desktop keep the same `tel:` / `sms:` links the app already used.
class PhoneLauncher {
  PhoneLauncher._();

  static const MethodChannel _channel = MethodChannel('nuvora.rider/phone');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Opens the default dialer with the buyer's number filled in.
  ///
  /// Nothing is dialled automatically. Returns false when the number is not
  /// usable or no app could be opened.
  static Future<bool> call(String rawNumber) async {
    final number = cleanPhoneNumber(rawNumber);
    if (number == null) return false;

    if (_isAndroid) {
      final opened = await _android('dial', {'number': number});
      if (opened) return true;
    }

    return launchUrl(
      Uri(scheme: 'tel', path: number),
      mode: LaunchMode.externalApplication,
    );
  }

  /// Opens the default message app to [rawNumber] with [message] prepared.
  static Future<bool> message({
    required String rawNumber,
    required String message,
  }) async {
    final number = cleanPhoneNumber(rawNumber);
    if (number == null) return false;

    if (_isAndroid) {
      final opened = await _android('sms', {
        'number': number,
        'body': message,
      });
      if (opened) return true;
    }

    final uri = buyerSmsUri(rawNumber: rawNumber, message: message);
    if (uri == null) return false;

    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// True only when the platform channel reported that it opened the app, so
  /// the caller can fall back to the `tel:` / `sms:` link instead.
  static Future<bool> _android(
    String method,
    Map<String, Object?> arguments,
  ) async {
    try {
      final opened = await _channel.invokeMethod<bool>(method, arguments);
      return opened == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
