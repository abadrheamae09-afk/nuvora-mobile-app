import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nuvora_app/core/data/buyer_contact.dart';
import 'package:nuvora_app/core/data/rider_session.dart';
import 'package:nuvora_app/core/data/rider_work.dart';
import 'package:nuvora_app/features/dashboard/out_for_delivery_screen.dart';

RiderParcel deliveryParcel({
  int id = 42,
  String tracking = 'NVR-2600077',
  String buyer = 'Maria Santos',
  String contact = '0917 554 9821',
  String address = 'Unit 4B Green Residences, Brgy. Poblacion, Santa Cruz, Laguna',
  String notes = '',
  double? cashToCollect = 1250,
  RiderStage stage = RiderStage.onTheWayToBuyer,
  RiderProduct? product,
  Map<String, DateTime> events = const {},
}) {
  return RiderParcel(
    id: id,
    tracking: tracking,
    assignment: 'delivery',
    seller: 'Santa Cruz Station Hub',
    sellerAddress: '123 Hub Street',
    buyer: buyer,
    address: address,
    items: '1 parcel',
    fee: 50,
    etaLabel: 'Due 5:00 PM',
    stage: stage,
    statusName: 'on_the_way_to_buyer',
    contact: contact,
    notes: notes,
    cashToCollect: cashToCollect,
    product: product,
    buyerEvents: events,
  );
}

RiderProduct product({
  String name = 'Wrap Midi Dress — Rosewood',
  String category = 'Apparel',
  double? weight = 0.65,
  List<RiderProductLine> lines = const [],
  int? count,
}) {
  return RiderProduct(
    name: name,
    category: category,
    weightKg: weight,
    count: count ?? (lines.isEmpty ? 1 : lines.length),
    lines: lines,
  );
}

Future<void> pumpScreen(WidgetTester tester, RiderParcel parcel) async {
  await tester.pumpWidget(
    MaterialApp(
      home: OutForDeliveryScreen(
        parcel: parcel,
        onArrived: () async {},
        onUnreachable: () async {},
        onRefresh: () async => null,
        onOpenRoute: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RiderSession.instance.id = 7;
    RiderSession.instance.name = 'Ako Rider';
  });

  tearDown(RiderSession.instance.clear);

  group('parcel payload', () {
    test('the product name comes from the seller-assigned lines', () {
      final row = {
        'id': 5,
        'tracking': 'NVR-2600077',
        'assignment': 'delivery',
        'stage': 'on_the_way_to_buyer',
        'product': {
          'name': 'Wrap Midi Dress — Rosewood',
          'category': 'Apparel',
          'weight_kg': 0.65,
          'count': 1,
          'items': [
            {
              'name': 'Wrap Midi Dress — Rosewood',
              'qty': 1,
              'category': 'Apparel',
              'weight_kg': 0.65,
            },
          ],
        },
      };

      final parcel = RiderWorkStore.parcelFromAssignment(row);

      expect(parcel.product?.name, 'Wrap Midi Dress — Rosewood');
      expect(parcel.product?.weightKg, 0.65);
      expect(parcel.product?.category, 'Apparel');
      expect(parcel.product?.moreLabel, isNull);
    });

    test('a multi-item order reports the further items', () {
      final parcel = RiderWorkStore.parcelFromAssignment({
        'id': 6,
        'tracking': 'NVR-2600078',
        'assignment': 'delivery',
        'stage': 'on_the_way_to_buyer',
        'product': {
          'name': 'Linen Shirt',
          'category': 'Apparel',
          'weight_kg': 1.2,
          'count': 3,
          'items': [
            {'name': 'Linen Shirt', 'qty': 2, 'category': 'Apparel'},
            {'name': 'Canvas Tote', 'qty': 1, 'category': 'Bags'},
            {'name': 'Straw Hat', 'qty': 1, 'category': 'Accessories'},
          ],
        },
      });

      expect(parcel.product?.moreLabel, '+2 more items');
      expect(parcel.product?.lines, hasLength(3));
    });

    test('the real buyer notification times are read, missing ones stay absent',
        () {
      final sent = DateTime.utc(2026, 11, 13, 7, 45);

      final parcel = RiderWorkStore.parcelFromAssignment({
        'id': 7,
        'tracking': 'NVR-2600079',
        'assignment': 'delivery',
        'stage': 'on_the_way_to_buyer',
        'buyer_notifications': {
          'parcel_picked_up': '2026-11-13T01:15:00+00:00',
          'out_for_delivery': sent.toIso8601String(),
        },
      });

      expect(parcel.pickedUpAt, DateTime.utc(2026, 11, 13, 1, 15));
      expect(parcel.outForDeliveryAt, sent);
      expect(parcel.atHubAt, isNull);
      expect(parcel.completedAt, isNull);
    });

    test('a COD parcel keeps its amount and a prepaid one has none', () {
      final cod = deliveryParcel(cashToCollect: 1250);
      final prepaid = deliveryParcel(cashToCollect: null);

      expect(cod.isCod, isTrue);
      expect(cod.cashToCollect, 1250);
      expect(prepaid.isCod, isFalse);
    });
  });

  group('call and chat links', () {
    test('the buyer number is cleaned for the dialer', () {
      expect(cleanPhoneNumber('0917 554 9821'), '+639175549821');
      expect(cleanPhoneNumber('0917-554-9821'), '+639175549821');
      expect(cleanPhoneNumber('+63 917 554 9821'), '+639175549821');
      expect(cleanPhoneNumber('9175549821'), '+639175549821');
      expect(cleanPhoneNumber('   '), isNull);
      expect(cleanPhoneNumber('n/a'), isNull);
      expect(cleanPhoneNumber('12345'), isNull);
    });

    test('the dialer link carries the cleaned number', () {
      final uri = buyerTelUri('0917 554 9821');
      expect(uri?.toString(), 'tel:+639175549821');
      expect(buyerTelUri(''), isNull);
    });

    test('Android puts the message after "?", iPhone after "&"', () {
      const message = 'Hello\nLine two 💚';

      final android = buyerSmsUri(
        rawNumber: '0917 554 9821',
        message: message,
        applePlatform: false,
      )!;
      final apple = buyerSmsUri(
        rawNumber: '0917 554 9821',
        message: message,
        applePlatform: true,
      )!;

      expect(android.toString(), startsWith('sms:+639175549821?body='));
      expect(apple.toString(), startsWith('sms:+639175549821&body='));
      expect(android.toString(), contains('%0A'));
      expect(apple.toString(), contains('%0A'));

      final body = Uri.decodeComponent(
        android.toString().split('body=').last,
      );
      expect(body, message);
    });

    test('an unreadable number builds no link at all', () {
      expect(buyerSmsUri(rawNumber: 'unknown', message: 'Hi'), isNull);
    });
  });

  group('NUVORA message', () {
    test('uses the real tracking number, rider name and COD amount', () {
      final message = outForDeliveryMessage(
        trackingNumber: 'NVR-2600077',
        riderName: 'Ako Rider',
        isCod: true,
        codAmount: 1250,
      );

      expect(message, contains('NUVORA DELIVERY UPDATE! 📦'));
      expect(message, contains('Tracking Number: NVR-2600077'));
      expect(message, contains('Delivery Rider: Ako Rider'));
      expect(message, contains('COD Amount: ₱1,250.00'));
      expect(
        message,
        contains(
          'You may pay in cash or through online payment when your rider '
          'arrives.',
        ),
      );
      expect(message, contains('Thank you for shopping with NUVORA! 💚'));
    });

    test('the prepaid version replaces the COD lines', () {
      final message = outForDeliveryMessage(
        trackingNumber: 'NVR-2600080',
        riderName: 'Ako Rider',
        isCod: false,
      );

      expect(message, contains('Payment: Already paid online'));
      expect(message, contains('No payment is needed upon delivery.'));
      expect(message, isNot(contains('COD Amount')));
      expect(message, isNot(contains('You may pay in cash')));
    });

    test('no sample value appears when the real values are used', () {
      final message = outForDeliveryMessage(
        trackingNumber: 'NVR-2600077',
        riderName: 'Ako Rider',
        isCod: true,
        codAmount: 1250,
      );

      expect(message, isNot(contains('Maria Santos')));
      expect(message, isNot(contains('Wrap Midi Dress')));
      expect(message, isNot(contains('3:45 PM')));
    });

    test('peso amounts are grouped with two decimals', () {
      expect(pesoLabel(1250), '₱1,250.00');
      expect(pesoLabel(98.5), '₱98.50');
      expect(pesoLabel(1234567.891), '₱1,234,567.89');
    });
  });

  group('screen', () {
    testWidgets('shows the real parcel details and product name', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        deliveryParcel(
          product: product(),
          notes: 'Ring the doorbell twice.',
          events: {
            'out_for_delivery': DateTime.utc(2026, 11, 13, 7, 45),
            'parcel_picked_up': DateTime.utc(2026, 11, 13, 1, 15),
          },
        ),
      );

      expect(find.text('Out for Delivery'), findsOneWidget);
      expect(find.text('WAYBILL #NVR-2600077'), findsOneWidget);
      expect(find.text('Wrap Midi Dress — Rosewood'), findsOneWidget);
      expect(find.textContaining('₱1,250.00'), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
      expect(find.text('+639175549821'), findsOneWidget);
      expect(find.text('Ring the doorbell twice.'), findsOneWidget);
      expect(find.text('AUTOMATED NOTICE SENT'), findsOneWidget);
      expect(find.text('Step 3 of 4'), findsOneWidget);
    });

    testWidgets('hides the automated notice card when nothing was sent', (
      tester,
    ) async {
      await pumpScreen(tester, deliveryParcel(product: product()));

      expect(find.text('AUTOMATED NOTICE SENT'), findsNothing);
    });

    testWidgets('a missing buyer number disables Call and Chat', (tester) async {
      await pumpScreen(
        tester,
        deliveryParcel(contact: '', product: product()),
      );

      expect(find.text('No buyer number available'), findsOneWidget);
      expect(find.text('+639175549821'), findsNothing);

      final call = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Call Buyer'),
      );
      final chat = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Chat Buyer'),
      );
      expect(call.onPressed, isNull);
      expect(chat.onPressed, isNull);
    });

    testWidgets('a missing tracking number disables Chat', (tester) async {
      await pumpScreen(
        tester,
        deliveryParcel(tracking: '', product: product()),
      );

      final chat = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Chat Buyer'),
      );
      expect(chat.onPressed, isNull);
    });

    testWidgets('a finished delivery hides the number and disables both', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        deliveryParcel(
          stage: RiderStage.delivered,
          product: product(),
        ),
      );

      expect(find.text('+639175549821'), findsNothing);

      final call = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Call Buyer'),
      );
      final chat = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Chat Buyer'),
      );
      expect(call.onPressed, isNull);
      expect(chat.onPressed, isNull);
    });

    testWidgets('a multi-item order shows "+ more items" and the full list', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        deliveryParcel(
          product: product(
            name: 'Linen Shirt',
            category: 'Apparel',
            weight: 1.2,
            count: 3,
            lines: const [
              RiderProductLine(name: 'Linen Shirt', category: 'Apparel', qty: 2),
              RiderProductLine(name: 'Canvas Tote', category: 'Bags'),
              RiderProductLine(name: 'Straw Hat', category: 'Accessories'),
            ],
          ),
        ),
      );

      expect(find.text('Linen Shirt'), findsOneWidget);
      expect(find.text('+2 more items'), findsOneWidget);

      await tester.ensureVisible(find.text('Linen Shirt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Linen Shirt'));
      await tester.pumpAndSettle();

      expect(find.text('3 items in this parcel'), findsOneWidget);
      expect(find.text('Canvas Tote'), findsOneWidget);
      expect(find.text('Straw Hat'), findsOneWidget);
    });

    testWidgets('fits a small phone and wraps long names and addresses', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await pumpScreen(
        tester,
        deliveryParcel(
          product: product(
            name: 'Handwoven Oversized Linen Shirt with Embroidered Details',
          ),
          address:
              'Unit 4B Green Residences, Barangay Poblacion, Santa Cruz, '
              'Laguna, near the Poblacion Catholic Plaza',
          notes: 'Ring the doorbell twice and keep ₱1,500 ready if requested.',
        ),
      );

      expect(find.text('Step 3 of 4'), findsOneWidget);
      expect(find.text('Arrived at Buyer Location'), findsOneWidget);
    });

    testWidgets('arrived asks the rider to confirm before the next state', (
      tester,
    ) async {
      var arrived = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: OutForDeliveryScreen(
            parcel: deliveryParcel(product: product()),
            onArrived: () async => arrived++,
            onUnreachable: () async {},
            onRefresh: () async => null,
            onOpenRoute: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Arrived at Buyer Location'));
      await tester.pumpAndSettle();

      expect(find.text("Arrived at the buyer's location?"), findsOneWidget);
      expect(arrived, 0);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(arrived, 1);
    });
  });
}
