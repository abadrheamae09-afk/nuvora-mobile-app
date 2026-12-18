// ============================================================
// write_review_screen.dart
// Write or edit the review for one delivered order item.
// Uses POST /api/buyer/orders/{order}/items/{item}/review and
// PUT /api/buyer/reviews/{review}; returns true to the order page
// when the review was saved so the item state refreshes.
// ============================================================

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';
import '../../core/widgets/buyer_product_image.dart';

class _N {
  static const primary = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const sageWash = Color(0xFFE8F0EA);
  static const surface = Color(0xFFFCF9F8);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const outlineVariant = Color(0xFFC1C8C2);
  static const outline = Color(0xFF727973);
  static const onSurface = Color(0xFF1C1B1B);
  static const amber = Color(0xFFFABC4D);
  static const danger = Color(0xFFB3261E);

  static const serifFamily = 'PlayfairDisplay';
  static const sansFamily = 'PlusJakartaSans';
}

TextStyle _serif({
  double size = 18,
  FontWeight weight = FontWeight.w600,
  Color color = _N.primary,
}) =>
    TextStyle(
      fontFamily: _N.serifFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );

TextStyle _sans({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = _N.onSurface,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: _N.sansFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

class BuyerWriteReviewScreen extends StatefulWidget {
  const BuyerWriteReviewScreen({
    super.key,
    required this.orderId,
    required this.item,
    this.orderNumber,
  });

  final int orderId;
  final String? orderNumber;
  final Map<String, dynamic> item;

  @override
  State<BuyerWriteReviewScreen> createState() => _BuyerWriteReviewScreenState();
}

class _BuyerWriteReviewScreenState extends State<BuyerWriteReviewScreen> {
  final _bodyCtrl = TextEditingController();
  final _picker = ImagePicker();

  final List<BuyerUpload> _photos = [];
  int _rating = 0;
  bool _maskName = true;
  bool _saving = false;
  String? _error;

  Map<String, dynamic>? get _existingReview {
    final review = widget.item['review'];
    return review is Map ? Map<String, dynamic>.from(review) : null;
  }

  int get _itemId => (widget.item['id'] as num?)?.toInt() ?? 0;

  bool get _editing => _existingReview != null;

  List<String> get _existingPhotos {
    final review = _existingReview;
    final photos = review?['photos'];
    if (photos is! List) return const [];
    return [
      for (final photo in photos)
        if (photo != null && photo.toString().isNotEmpty) photo.toString(),
    ];
  }

  @override
  void initState() {
    super.initState();
    final review = _existingReview;
    if (review != null) {
      _rating = (review['rating'] as num?)?.toInt() ?? 0;
      _bodyCtrl.text = (review['body'] ?? '').toString();
    }
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_photos.length >= 5) {
      _snack('You can add up to 5 photos.');
      return;
    }

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        _snack('Choose a photo smaller than 5 MB.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _photos.add(BuyerUpload(
          bytes: bytes,
          name: picked.name.isEmpty ? 'review_photo.jpg' : picked.name,
        ));
      });
    } catch (_) {
      _snack('Could not open your photos.');
    }
  }

  Future<void> _submit() async {
    if (_rating < 1) {
      setState(() => _error = 'Choose a star rating.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final existing = _existingReview;
      if (existing != null) {
        await BuyerApi.instance.updateReview(
          reviewId: (existing['id'] as num?)?.toInt() ?? 0,
          rating: _rating,
          body: _bodyCtrl.text.trim(),
          maskName: _maskName,
          photos: _photos,
        );
      } else {
        await BuyerApi.instance.submitReview(
          orderId: widget.orderId,
          itemId: _itemId,
          rating: _rating,
          body: _bodyCtrl.text.trim(),
          maskName: _maskName,
          photos: _photos,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_editing
              ? 'Your review has been updated.'
              : 'Thank you! Your review has been posted.'),
          backgroundColor: _N.primary,
        ),
      );
      Navigator.pop(context, true);
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save your review. Check your connection.';
      });
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: _N.danger),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _N.surface,
      appBar: AppBar(
        backgroundColor: _N.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _N.primary,
        title: Text(_editing ? 'Edit Review' : 'Write a Review',
            style: _serif(size: 19)),
      ),
      bottomNavigationBar: const BuyerNavBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, kBuyerNavBottomPadding),
        children: [
          _buildItemCard(),
          const SizedBox(height: 14),
          _buildRatingCard(),
          const SizedBox(height: 14),
          _buildBodyCard(),
          const SizedBox(height: 14),
          _buildPhotosCard(),
          const SizedBox(height: 14),
          _buildNameCard(),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: _sans(size: 12.5, color: _N.danger)),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _saving ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _N.primary,
                disabledBackgroundColor: _N.outlineVariant,
                shape: const StadiumBorder(),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _editing ? 'Save Changes' : 'Post Review',
                      style: _sans(
                        size: 14,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard() {
    final image = widget.item['image'];
    final name = (widget.item['name'] ?? 'Product').toString();
    final store = (widget.item['store_name'] ?? 'NUVORA Store').toString();

    return _card(
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 62,
              height: 62,
              child: BuyerProductImage(
                url: image,
                label: name,
                iconSize: 22,
                backgroundColor: _N.sageWash,
                placeholderColor: _N.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _sans(size: 13.5, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(store,
                    style: _sans(size: 11.5, color: _N.outline)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your rating', style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _rating = i),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    i <= _rating ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 34,
                    color: _N.amber,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _rating == 0
                ? 'Tap a star to rate this product.'
                : _ratingLabels[_rating - 1],
            style: _sans(size: 12, color: _N.outline),
          ),
        ],
      ),
    );
  }

  static const _ratingLabels = [
    'Poor',
    'Fair',
    'Good',
    'Very good',
    'Excellent',
  ];

  Widget _buildBodyCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your review',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(
            controller: _bodyCtrl,
            maxLines: 5,
            maxLength: 500,
            style: _sans(size: 13),
            decoration: InputDecoration(
              hintText: 'What did you like or dislike? Was the quality as '
                  'expected?',
              hintStyle: _sans(size: 12.5, color: _N.outline),
              filled: true,
              fillColor: _N.surfaceLow,
              counterStyle: _sans(size: 10.5, color: _N.outline),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosCard() {
    final existing = _existingPhotos;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Photos (optional)',
              style: _sans(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          SizedBox(
            height: 72,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final url in existing)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: BuyerProductImage(
                          url: url,
                          iconSize: 20,
                          backgroundColor: _N.sageWash,
                          placeholderColor: _N.primary,
                        ),
                      ),
                    ),
                  ),
                for (final photo in _photos)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: Image.memory(
                          Uint8List.fromList(photo.bytes),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                InkWell(
                  onTap: _pickPhoto,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: _N.sageWash,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _N.outlineVariant,
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: const Icon(Icons.add_a_photo_outlined,
                        size: 22, color: _N.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _editing && existing.isNotEmpty
                ? 'Adding new photos replaces the current ones.'
                : 'Add up to 5 photos of the product.',
            style: _sans(size: 11, color: _N.outline),
          ),
        ],
      ),
    );
  }

  Widget _buildNameCard() {
    return _card(
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        activeTrackColor: _N.secondary,
        value: _maskName,
        onChanged: (value) => setState(() => _maskName = value),
        title: Text('Keep my name private',
            style: _sans(size: 13, weight: FontWeight.w600)),
        subtitle: Text(
          _maskName
              ? 'Other buyers see your first name and last initial.'
              : 'Other buyers see your full name.',
          style: _sans(size: 11.5, color: _N.outline),
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _N.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x4DC1C8C2)),
      ),
      child: child,
    );
  }
}
