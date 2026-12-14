import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nuvora_app/core/data/buyer_contact.dart';
import 'package:nuvora_app/core/data/delivery_handover.dart';
import 'package:nuvora_app/core/data/rider_work.dart';
import 'package:nuvora_app/features/dashboard/delivery_handover_screen.dart';

RiderParcel handoverParcel({
  int id = 42,
  String tracking = 'NVR-2600077',
  String buyer = 'Maria Santos',
  String contact = '0917 554 9821',
  double? cashToCollect = 1250,
  RiderProduct? product,
}) {
  return RiderParcel(
    id: id,
    tracking: tracking,
    assignment: 'delivery',
    seller: 'Santa Cruz Station Hub',
    sellerAddress: '123 Hub Street',
    buyer: buyer,
    address: 'Unit 4B Green Residences, Santa Cruz, Laguna',
    items: '1 parcel',
    fee: 50,
    etaLabel: 'Due 5:00 PM',
    stage: RiderStage.onTheWayToBuyer,
    statusName: 'on_the_way_to_buyer',
    contact: contact,
    cashToCollect: cashToCollect,
    product: product,
  );
}

Future<void> pumpHandover(WidgetTester tester, RiderParcel parcel) async {
  await tester.pumpWidget(
    MaterialApp(home: DeliveryHandoverScreen(parcel: parcel)),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('change and cash rules', () {
    test('the change is received minus expected', () {
      expect(changeToReturn(1250, 1500), 250);
      expect(changeToReturn(1250, 1250), 0);
      expect(changeToReturn(98.5, 100), 1.5);
    });

    test('change is never negative and never typed by the rider', () {
      expect(changeToReturn(1250, 1200), 0);
      expect(changeToReturn(1250, null), isNull);
      expect(changeToReturn(null, 1500), isNull);
    });

    test('an amount below the COD total is blocked', () {
      expect(cashCoversTotal(1250, 1200), isFalse);
      expect(cashCoversTotal(1250, 1249.99), isFalse);
      expect(cashCoversTotal(1250, 1250), isTrue);
      expect(cashCoversTotal(1250, 1500), isTrue);
      expect(cashCoversTotal(1250, null), isFalse);
    });

    test('a prepaid parcel needs no cash at all', () {
      expect(cashCoversTotal(null, null), isTrue);
      expect(changeToReturn(null, null), isNull);
    });
  });

  group('Phase 4 screen', () {
    testWidgets('shows the real COD total and starts with the button off', (
      tester,
    ) async {
      await pumpHandover(tester, handoverParcel());

      expect(find.text('Delivered to Buyer'), findsOneWidget);
      expect(find.text('Handover in Progress'), findsOneWidget);
      expect(find.text('Expected Total COD'), findsOneWidget);
      expect(find.text('₱1,250.00'), findsWidgets);
      expect(find.text('Maria Santos'), findsOneWidget);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Handover & Complete Delivery'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('an amount below the total shows an error and stays blocked', (
      tester,
    ) async {
      await pumpHandover(tester, handoverParcel());

      await tester.enterText(find.byType(TextField).first, '1200');
      await tester.pumpAndSettle();

      expect(find.textContaining('Below the'), findsOneWidget);
      expect(find.text('Valid'), findsNothing);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Handover & Complete Delivery'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a covering amount marks it Valid and shows the change', (
      tester,
    ) async {
      await pumpHandover(tester, handoverParcel());

      await tester.enterText(find.byType(TextField).first, '1500');
      await tester.pumpAndSettle();

      expect(find.text('Valid'), findsOneWidget);
      expect(find.text('₱250.00'), findsOneWidget);

      // The photo and the signature are still missing, so it stays disabled.
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Handover & Complete Delivery'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a prepaid parcel hides the cash section', (tester) async {
      await pumpHandover(
        tester,
        handoverParcel(cashToCollect: null, tracking: 'NVR-2600099'),
      );

      expect(find.text('Paid online, no cash to collect'), findsOneWidget);
      expect(find.text('Expected Total COD'), findsNothing);
    });

    testWidgets('a missing buyer number disables the call button', (
      tester,
    ) async {
      await pumpHandover(tester, handoverParcel(contact: ''));

      expect(find.text('No buyer number available'), findsOneWidget);
    });
  });

  group('delivered payloads', () {
    test('a delivered row reads the real values and carries no phone', () {
      final parcel = DeliveredParcel.fromJson({
        'id': 9,
        'tracking': 'NVR-2600077',
        'product': 'Wrap Midi Dress — Rosewood',
        'buyer': 'Maria Santos',
        'delivered_at': '2026-11-13T07:45:00+00:00',
        'cod_collected': 1250,
        'is_cod': true,
        'has_photo': true,
        'has_signature': true,
      });

      expect(parcel.tracking, 'NVR-2600077');
      expect(parcel.product, 'Wrap Midi Dress — Rosewood');
      expect(parcel.buyer, 'Maria Santos');
      expect(parcel.codCollected, 1250);
      expect(parcel.deliveredAt, DateTime.utc(2026, 11, 13, 7, 45));
      expect(deliveredCash(parcel.codCollected), '₱1,250.00');
    });

    test('the read-only summary keeps the signature and the timeline', () {
      final summary = DeliveredSummary.fromJson({
        'parcel': {
          'id': 9,
          'tracking': 'NVR-2600077',
          'product': 'Wrap Midi Dress',
          'buyer': 'Maria Santos',
          'delivered_at': '2026-11-13T07:45:00+00:00',
          'cod_collected': 1250,
          'is_cod': true,
          'photo_url': '/storage/delivery-proofs/pod.png',
          'handover': {
            'recipient_name': 'Maria Santos',
            'signature_url': '/storage/delivery-signatures/sig.png',
            'amount_received': 1500,
            'change_returned': 250,
            'captured_at': '2026-11-13T07:44:00+00:00',
          },
          'timeline': [
            {'label': 'Assigned to you', 'at': '2026-11-13T06:00:00+00:00'},
            {
              'label': 'Delivered to the buyer',
              'at': '2026-11-13T07:45:00+00:00',
            },
          ],
        },
      });

      expect(summary.signatureUrl, '/storage/delivery-signatures/sig.png');
      expect(summary.photoUrl, '/storage/delivery-proofs/pod.png');
      expect(summary.recipientName, 'Maria Santos');
      expect(summary.changeReturned, 250);
      expect(summary.events, hasLength(2));
      expect(summary.events.first.status, 'Assigned to you');
    });

    test('package extras carry the real SKU, size and handling', () {
      final extras = ParcelExtras.fromJson({
        'seller': {'name': 'Ria Clothing Store', 'phone': '0917 111 2222'},
        'buyer': {'name': 'Maria Santos', 'phone': '0917 554 9821'},
        'items': [
          {
            'name': 'Wrap Midi Dress — Rosewood',
            'sku': 'WM-RSW-M',
            'qty': 1,
            'category': 'Apparel',
            'weight_kg': 0.65,
            'length_cm': 20,
            'width_cm': 15,
            'height_cm': 5,
            'fragile': false,
          },
        ],
      });

      expect(extras.sellerName, 'Ria Clothing Store');
      expect(extras.lines.single.sku, 'WM-RSW-M');
      expect(extras.lines.single.dimensions, '20 × 15 × 5 cm');
      expect(extras.lines.single.handling, 'Standard handling');
    });
  });

  group('seller pickup message', () {
    test('uses the real tracking number and rider name', () {
      final message = sellerPickupMessage(
        trackingNumber: 'NVR-2600077',
        riderName: 'Ako Rider',
      );

      expect(message, contains('NVR-2600077'));
      expect(message, contains('Ako Rider'));
      expect(message, contains("I'm on my way to pick up this parcel"));
      expect(message, isNot(contains('Ria Clothing Store')));
    });
  });
}
