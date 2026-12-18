// ============================================================
// home_theme.dart
// Design tokens and text helpers for the buyer Home screen.
//
// "Botanical Boutique" palette, matching buyer_login_screen.dart:
// Playfair Display for headings/brand, Plus Jakarta Sans for body.
// UI only — no data, no API, no state.
// ============================================================

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class HomeColors {
  HomeColors._();

  /// Page canvas.
  static const background = Color(0xFFF5F5F5);

  /// Header / primary green.
  static const forest = Color(0xFF163826);

  /// Banner gradient stops.
  static const bannerStart = Color(0xFF152A1F);
  static const bannerMid = Color(0xFF1E3A2B);
  static const bannerEnd = Color(0xFF2D5A42);

  static const card = Colors.white;
  static const linen = Color(0xFFFBF9F5);
  static const imageBg = Color(0xFFF5F3EF);

  /// Hairline borders on cards.
  static const hairline = Color(0x80C2C8C2); // 50%
  static const hairlineSoft = Color(0x66C2C8C2); // 40%

  /// Text.
  static const ink = Color(0xFF1B1C1A);
  static const inkSoft = Color(0xFF424843);
  static const muted = Color(0xFF727973);

  /// Price / sale / badge red.
  static const red = Color(0xFFEE4D2D);

  /// Discount ribbon yellow.
  static const amber = Color(0xFFFBBF24);
  static const stone900 = Color(0xFF1C1917);

  /// Emerald accents.
  static const emerald = Color(0xFF047857);
  static const emeraldLight = Color(0xFFA7F3D0);

  /// Rating star.
  static const star = Color(0xFFF59E0B);

  /// Flash-deal progress bar.
  static const orange100 = Color(0xFFFFEDD5);
  static const orange400 = Color(0xFFFB923C);

  /// Soft forest-tinted shadow.
  static const shadow = Color(0x14163826);
}

TextStyle homeJakarta({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = HomeColors.ink,
  double? letterSpacing,
  double? height,
}) => GoogleFonts.plusJakartaSans(
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: letterSpacing,
  height: height,
);

TextStyle homePlayfair({
  double size = 22,
  FontWeight weight = FontWeight.w700,
  Color color = HomeColors.forest,
  double? letterSpacing,
  double? height,
}) => GoogleFonts.playfairDisplay(
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: letterSpacing,
  height: height,
);

/// `₱1,299` / `₱499.50` — the same money format the rest of the app uses.
String homeMoney(num value) {
  final hasCents = value % 1 != 0;
  final parts = value.toStringAsFixed(hasCents ? 2 : 0).split('.');
  final digits = parts.first;
  final buffer = StringBuffer();

  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }

  return '₱$buffer${parts.length > 1 ? '.${parts.last}' : ''}';
}

/// `1200` -> `1.2k`, used for review and sold counts.
String homeCompactCount(int count) {
  if (count >= 1000) {
    final k = count / 1000;
    return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
  }
  return '$count';
}
