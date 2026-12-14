// ============================================================
// photo_search.dart
// On-device image labeling for Search by photo.
//
// Google ML Kit reads the image on the phone; nothing is uploaded.
// The returned labels are short, everyday nouns ("bottle", "dress",
// "headphones") that the existing catalogue endpoints can match.
// ============================================================

import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

class PhotoSearch {
  PhotoSearch._();

  /// Labels that describe the photo itself rather than a product.
  /// Showing these as search chips would look silly and produce
  /// meaningless matches.
  static const Set<String> _generic = {
    'product',
    'design',
    'font',
    'graphics',
    'art',
    'illustration',
    'pattern',
    'logo',
    'technology',
    'electronic device',
    'gadget',
    'material',
    'room',
    'indoor',
    'outdoor',
    'person',
    'human',
    'clothing',
    'fashion',
    'sleeve',
    'neck',
    'joint',
    'arm',
    'hand',
    'finger',
    'leg',
    'foot',
    'skin',
    'tree',
    'plant',
    'flower',
    'grass',
    'sky',
    'water',
    'wood',
    'floor',
    'wall',
    'table',
    'chair',
    'furniture',
    'light',
    'window',
    'building',
    'house',
    'vehicle',
    'car',
    'wheel',
    'tire',
    'road',
    'street',
    'bag',
    'text',
    'brand',
    'label',
    'paper',
    'plastic',
    'metal',
    'glass',
    'public space',
    'recreation',
    'leisure',
    'fun',
    'yellow',
    'white',
    'black',
    'blue',
    'green',
    'red',
    'brown',
  };

  /// Returns up to six useful keywords, strongest label first.
  /// Throws when ML Kit cannot read the image; callers show a
  /// friendly retry message.
  static Future<List<String>> labelsForPath(String path) async {
    final labeler = ImageLabeler(
      options: ImageLabelerOptions(confidenceThreshold: 0.45),
    );

    try {
      final labels = await labeler.processImage(InputImage.fromFilePath(path));
      labels.sort((a, b) => b.confidence.compareTo(a.confidence));

      final keywords = <String>[];
      for (final label in labels) {
        final text = label.label
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        if (text.length < 3 || _generic.contains(text)) continue;
        if (keywords.contains(text)) continue;

        keywords.add(text);
        if (keywords.length == 6) break;
      }
      return keywords;
    } finally {
      await labeler.close();
    }
  }
}
