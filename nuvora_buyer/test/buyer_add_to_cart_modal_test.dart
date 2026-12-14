import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:nuvora_buyer/core/widgets/buyer_add_to_cart_modal.dart';

void main() {
  setUpAll(() {
    // Tests never download fonts.
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late BuildContext hostContext;
  var viewCartCalls = 0;

  Widget host({int cartCount = 2}) => MaterialApp(
        home: Builder(
          builder: (context) {
            hostContext = context;
            return Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => BuyerAddToCartModal.show(
                    context,
                    productName: 'Cotton Shirt',
                    cartCount: cartCount,
                    onViewCart: () => viewCartCalls++,
                  ),
                  child: const Text('add'),
                ),
              ),
            );
          },
        ),
      );

  setUp(() => viewCartCalls = 0);

  Future<void> open(WidgetTester tester, {int cartCount = 2}) async {
    await tester.pumpWidget(host(cartCount: cartCount));
    await tester.tap(find.text('add'));
    // Push the dialog route and finish its entrance animation without
    // burning the ink-splash time pumpAndSettle would advance.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('shows the product once and closes itself after ~2 seconds',
      (tester) async {
    await open(tester);

    expect(find.text('Added to cart'), findsOneWidget);
    expect(find.text('Cotton Shirt'), findsOneWidget);
    expect(find.text('2 items in your cart'), findsOneWidget);
    expect(BuyerAddToCartModal.isVisible, isTrue);

    // Still there just before the timer fires.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('Added to cart'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.text('Added to cart'), findsNothing);
    expect(BuyerAddToCartModal.isVisible, isFalse);
  });

  testWidgets('closes with the close button, outside tap and back button',
      (tester) async {
    // Close button.
    await open(tester);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Added to cart'), findsNothing);

    // Tap outside the card.
    await open(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('Added to cart'), findsNothing);

    // System back.
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Added to cart'), findsNothing);
  });

  testWidgets('a second add refreshes the same modal and restarts the timer',
      (tester) async {
    await open(tester);
    await tester.pump(const Duration(milliseconds: 1500));

    // The buyer adds another item while the modal is open.
    unawaited(BuyerAddToCartModal.show(
      hostContext,
      productName: 'Linen Trousers',
      cartCount: 3,
      onViewCart: () => viewCartCalls++,
    ));
    await tester.pump();

    expect(find.text('Added to cart'), findsOneWidget, reason: 'no stacking');
    expect(find.text('Linen Trousers'), findsOneWidget);
    expect(find.text('3 items in your cart'), findsOneWidget);

    // The restarted timer keeps it on screen past the first deadline.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('Added to cart'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Added to cart'), findsNothing);
  });

  testWidgets('View cart closes the modal and opens the cart once',
      (tester) async {
    await open(tester);

    await tester.tap(find.text('View cart'));
    await tester.pumpAndSettle();

    expect(find.text('Added to cart'), findsNothing);
    expect(viewCartCalls, 1);
    expect(BuyerAddToCartModal.isVisible, isFalse);
  });
}
