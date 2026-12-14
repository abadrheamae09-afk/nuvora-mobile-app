import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nuvora_buyer/core/api/buyer_api.dart';
import 'package:nuvora_buyer/core/media/buyer_images.dart';
import 'package:nuvora_buyer/dashboard/mockup_screens/product_details_screen.dart';

Map<String, dynamic> _product(List<Map<String, dynamic>> images) => {
      'id': 1,
      'name': 'Test Product',
      'description': 'A product used by the image tests.',
      'price': 100,
      'stock': 5,
      'image': images.isEmpty ? null : images.first['url'],
      'images': images,
      'colors': const [],
      'sizes': const [],
      'variants': const [],
      'store': const {'id': 5, 'name': 'Test Store', 'verified': true},
    };

void main() {
  group('BuyerImages', () {
    test('keeps the API host for a photo saved on it', () {
      expect(
        BuyerImages.resolve('${BuyerImages.origin}/storage/products/a.jpg'),
        '${BuyerImages.origin}/storage/products/a.jpg',
      );
    });

    test('re-points a photo saved on localhost at the API host', () {
      final resolved =
          BuyerImages.resolve('http://localhost:8000/storage/products/a.jpg');
      expect(resolved, isNotNull);
      expect(resolved, startsWith('${BuyerImages.origin}/storage/'));
    });

    test('re-points a photo saved on an old private IP', () {
      final resolved =
          BuyerImages.resolve('http://192.168.1.36:8000/storage/p/a.jpg');
      expect(resolved, isNotNull);
      expect(resolved, startsWith('${BuyerImages.origin}/storage/'));
    });

    test('turns a relative storage path into an absolute URL', () {
      expect(
        BuyerImages.resolve('storage/products/a.jpg'),
        '${BuyerImages.origin}/storage/products/a.jpg',
      );
    });

    test('leaves an external CDN URL untouched', () {
      const url = 'https://cdn.example.com/a.jpg';
      expect(BuyerImages.resolve(url), url);
    });

    test('has no URL for an empty or missing photo', () {
      expect(BuyerImages.resolve(null), isNull);
      expect(BuyerImages.resolve(''), isNull);
    });
  });

  group('BuyerImages.forProduct', () {
    test('reads the website field, then the other payload names', () {
      final origin = BuyerImages.origin;

      expect(
        BuyerImages.forProduct({'image': 'storage/products/a.jpg'}),
        '$origin/storage/products/a.jpg',
      );
      expect(
        BuyerImages.forProduct({'image_url': '/storage/products/b.jpg'}),
        '$origin/storage/products/b.jpg',
      );
      expect(
        BuyerImages.forProduct({'thumbnail': 'storage/products/c.jpg'}),
        '$origin/storage/products/c.jpg',
      );
    });

    test('falls back to the first photo of the gallery', () {
      final origin = BuyerImages.origin;

      expect(
        BuyerImages.forProduct({
          'images': [
            {'url': 'storage/products/one.jpg'},
          ],
        }),
        '$origin/storage/products/one.jpg',
      );
    });

    test('has no URL for a product with no photo', () {
      expect(BuyerImages.forProduct(const {'name': 'No photo'}), isNull);
      expect(BuyerImages.forProduct(const {'images': []}), isNull);
    });
  });

  group('BuyerImages.galleryOf', () {
    test('reads every url and thumbnail of the API list', () {
      final images = BuyerImages.galleryOf({
        'images': [
          {'url': 'storage/products/1.jpg', 'thumb_url': 'storage/products/1_t.jpg'},
          {'url': 'storage/products/2.jpg', 'color': 'Black'},
        ],
      });

      expect(images.length, 2);
      expect(images.first.url, endsWith('/storage/products/1.jpg'));
      expect(images.first.thumbUrl, endsWith('/storage/products/1_t.jpg'));
      expect(images.last.color, 'Black');
    });

    test('reads a plain list of paths', () {
      final images = BuyerImages.galleryOf({
        'images': ['storage/products/a.jpg', 'storage/products/b.jpg'],
      });

      expect(images.length, 2);
      expect(images.first.thumbUrl, isEmpty);
    });

    test('reads a JSON string gallery and encodes spaces', () {
      final images = BuyerImages.galleryOf({
        'photos': '[{"url":"storage/products/wrap dress.jpg"}]',
      });

      expect(images.length, 1);
      expect(images.single.url, endsWith('/storage/products/wrap%20dress.jpg'));
    });

    test('skips empty rows and repeats', () {
      final images = BuyerImages.galleryOf({
        'images': [
          {'url': ''},
          {'url': 'storage/products/same.jpg'},
          {'url': 'storage/products/same.jpg'},
          {'url': null},
        ],
      });

      expect(images.length, 1);
    });
  });

  group('Product details gallery', () {
    testWidgets('shows a product whose payload only has a cover photo',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: MockupProductDetailsScreen(
          product: {
            'id': 3,
            'name': 'Cover Only',
            'price': 50,
            'stock': 3,
            'image': 'storage/products/cover.jpg',
            'images': null,
          },
        ),
      ));
      await tester.pump(const Duration(milliseconds: 400));

      // The cover becomes the gallery, so a real photo request is made.
      expect(find.byType(PageView), findsOneWidget);
      expect(find.byType(Image), findsWidgets);
    });

    testWidgets('shows the counter, thumbnails and every photo',
        (tester) async {
      final images = [
        for (var i = 1; i <= 4; i++)
          {
            'url': 'http://127.0.0.1:8000/storage/products/$i.jpg',
            'thumb_url': 'http://127.0.0.1:8000/storage/products/${i}_thumb.jpg',
            'color': i == 2 ? 'Black' : null,
          },
      ];

      await tester.pumpWidget(MaterialApp(
        home: MockupProductDetailsScreen(product: _product(images)),
      ));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('1 / 4'), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      // The visible photo plus the four real thumbnails.
      expect(find.byType(Image), findsAtLeastNWidgets(4));
    });

    testWidgets('opens the zoomable full-screen viewer from a photo',
        (tester) async {
      final images = [
        for (var i = 1; i <= 4; i++)
          {
            'url': 'http://127.0.0.1:8000/storage/products/$i.jpg',
            'thumb_url': '',
            'color': null,
          },
      ];

      await tester.pumpWidget(MaterialApp(
        home: MockupProductDetailsScreen(product: _product(images)),
      ));
      await tester.pump(const Duration(milliseconds: 400));

      await tester.flingFrom(
          const Offset(400, 200), const Offset(-500, 0), 1500);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('2 / 4'), findsOneWidget);

      await tester.tapAt(const Offset(400, 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('2 / 4'), findsOneWidget);
    });

    testWidgets('shows a placeholder instead of an empty gallery',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: MockupProductDetailsScreen(product: _product(const [])),
      ));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('1 / 4'), findsNothing);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(find.byType(PageView), findsNothing);
    });
  });
}
