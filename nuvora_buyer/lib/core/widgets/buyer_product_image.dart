// ============================================================
// buyer_product_image.dart
// One product photo widget for every buyer screen.
//
// It always fills the size its parent gives it (the cards use a
// square AspectRatio), shows a placeholder while the file is
// downloading, and falls back to a placeholder when the product
// has no photo or the URL fails. A card can therefore never look
// empty, even offline.
// ============================================================

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../media/buyer_images.dart';

class BuyerProductImage extends StatelessWidget {
  const BuyerProductImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.label,
    this.iconSize = 36,
    this.backgroundColor = const Color(0xFFF8FAF8),
    this.placeholderColor = const Color(0xFFC1C8C2),
    this.showProgress = true,
    this.cacheWidth,
  });

  /// Raw `image` value from the API (absolute or relative).
  final Object? url;

  final BoxFit fit;

  /// Screen-reader description, normally the product name.
  final String? label;

  final double iconSize;
  final Color backgroundColor;
  final Color placeholderColor;
  final bool showProgress;

  /// Decode width in pixels. Flutter keeps the decoded image in its memory
  /// cache, so a small value makes grids and thumbnails much lighter without
  /// changing the source file. Null decodes at the file's own size.
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final semanticLabel = (label ?? '').trim();

    // Store logos and banners saved through the website are sometimes a
    // base64 `data:` URL instead of a file. Image.network cannot load those,
    // but they are the buyer's real artwork, so decode and draw them.
    final inlineBytes = _dataUrlBytes(url);
    if (inlineBytes != null) {
      return Image.memory(
        inlineBytes,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: cacheWidth,
        semanticLabel: semanticLabel.isEmpty ? null : semanticLabel,
        errorBuilder: (_, __, ___) => _Placeholder(
          label: semanticLabel,
          iconSize: iconSize,
          backgroundColor: backgroundColor,
          color: placeholderColor,
          showProgress: false,
        ),
      );
    }

    final resolved = BuyerImages.resolve(url);

    if (resolved == null) {
      return _Placeholder(
        label: semanticLabel,
        iconSize: iconSize,
        backgroundColor: backgroundColor,
        color: placeholderColor,
        showProgress: false,
      );
    }

    return Image.network(
      resolved,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: cacheWidth,
      semanticLabel: semanticLabel.isEmpty ? null : semanticLabel,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return _Placeholder(
          label: semanticLabel,
          iconSize: iconSize,
          backgroundColor: backgroundColor,
          color: placeholderColor,
          showProgress: showProgress,
        );
      },
      errorBuilder: (_, __, ___) => _Placeholder(
        label: semanticLabel,
        iconSize: iconSize,
        backgroundColor: backgroundColor,
        color: placeholderColor,
        showProgress: false,
      ),
    );
  }
}

/// The bytes of an inline `data:image/...;base64,...` value, or null when
/// [url] is a normal URL, a path or not a readable image.
Uint8List? _dataUrlBytes(Object? url) {
  final value = (url ?? '').toString().trim();
  if (!value.startsWith('data:')) return null;

  final comma = value.indexOf(',');
  if (comma < 0) return null;
  if (!value.substring(5, comma).toLowerCase().contains('base64')) return null;

  try {
    return base64Decode(value.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.label,
    required this.iconSize,
    required this.backgroundColor,
    required this.color,
    required this.showProgress,
  });

  final String label;
  final double iconSize;
  final Color backgroundColor;
  final Color color;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: label.isEmpty ? 'Product image' : '$label image',
      child: Container(
        color: backgroundColor,
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.image_outlined, size: iconSize, color: color),
            if (showProgress)
              SizedBox(
                width: iconSize * 0.55,
                height: iconSize * 0.55,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: color,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
