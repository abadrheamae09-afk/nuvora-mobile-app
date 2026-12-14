import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nuvora_app/core/data/handover_checklist.dart';
import 'package:nuvora_app/core/data/rider_work.dart';
import 'package:nuvora_app/features/dashboard/hub_dropoff_screen.dart';

RiderParcel dropOffParcel({
  int id = 11,
  String tracking = 'NVR-2600077-PH',
  String items = '1 parcel',
  RiderHub? hub,
  RiderProduct? product,
  double? codAmount,
  String statusLabel = 'In Transit to Hub',
}) {
  return RiderParcel(
    id: id,
    tracking: tracking,
    assignment: 'pickup',
    seller: 'Wrap Midi Store',
    sellerAddress: '12 Seller Lane',
    buyer: 'Buyer Person',
    address: '8 Mabini Street, Poblacion, Los Baños',
    items: items,
    fee: 50,
    etaLabel: 'Assigned 2:15 PM',
    stage: RiderStage.onTheWayToHub,
    statusName: 'on_the_way_to_hub',
    hub: hub ??
        const RiderHub(
          id: 4,
          name: 'Bay Sorting Station Hub',
          address: '45 Rizal Avenue, Bay',
          municipality: 'Bay',
          phone: '0917 555 0100',
          manager: 'Station Manager',
          status: 'active',
        ),
    product: product,
    codAmount: codAmount,
    statusLabel: statusLabel,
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

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('drop-off payload', () {
    test('the product name changes with the parcel the seller assigned', () {
      final dress = RiderProduct.fromJson({
        'name': 'Wrap Midi Dress — Rosewood',
        'category': 'Apparel',
        'weight_kg': 0.65,
        'count': 1,
        'items': [
          {'name': 'Wrap Midi Dress — Rosewood', 'qty': 1, 'category': 'Apparel'},
        ],
      });
      final boots = RiderProduct.fromJson({
        'name': 'Trail Running Boots',
        'category': 'Footwear',
        'weight_kg': 1.2,
        'count': 1,
        'items': [
          {'name': 'Trail Running Boots', 'qty': 1, 'category': 'Footwear'},
        ],
      });

      expect(dress?.name, 'Wrap Midi Dress — Rosewood');
      expect(boots?.name, 'Trail Running Boots');
      expect(dress?.category, 'Apparel');
      expect(boots?.weightKg, 1.2);
    });

    test('a multi-item order reports the further items', () {
      final multi = RiderProduct.fromJson({
        'name': 'Linen Shirt',
        'category': 'Apparel',
        'weight_kg': 1.2,
        'count': 3,
        'items': [
          {'name': 'Linen Shirt', 'qty': 2, 'category': 'Apparel'},
          {'name': 'Canvas Tote', 'qty': 1, 'category': 'Bags'},
          {'name': 'Straw Hat', 'qty': 1, 'category': 'Accessories'},
        ],
      });

      expect(multi?.moreLabel, '+2 more items');
      expect(multi?.lines, hasLength(3));
      expect(product().moreLabel, isNull);
    });

    test('an order without product lines carries no product at all', () {
      expect(RiderProduct.fromJson(null), isNull);
      expect(RiderProduct.fromJson({'name': '', 'items': []}), isNull);
    });

    test('the hub block keeps only the values the station row has', () {
      final hub = RiderHub.fromJson({
        'id': 9,
        'name': 'Bay Sorting Station Hub',
        'address': '',
        'municipality': 'Bay',
        'phone': '',
        'manager': '',
        'status': 'inactive',
      });

      expect(hub?.name, 'Bay Sorting Station Hub');
      expect(hub?.hasPhone, isFalse);
      expect(hub?.addressLine, 'Bay');
      expect(hub?.isActive, isFalse);
      expect(RiderHub.fromJson({'name': ''}), isNull);
    });
  });

  group('handover checklist', () {
    test('a ticked checklist is kept when the rider leaves and comes back',
        () async {
      final store = HandoverChecklistStore.instance;
      final parcel = dropOffParcel();

      await store.load(parcel);
      expect(store.stateFor(parcel).done, 0);

      await store.toggle(parcel, HandoverChecklistItem.seal);
      expect(store.stateFor(parcel).isChecked(HandoverChecklistItem.seal), isTrue);
      expect(store.stateFor(parcel).done, 1);

      // Leaving the screen and starting the app again on the same phone.
      store.reset();
      await store.load(parcel);

      expect(store.stateFor(parcel).isChecked(HandoverChecklistItem.seal), isTrue);
      expect(store.stateFor(parcel).done, 1);
    });

    test('another parcel starts with an empty checklist', () async {
      final store = HandoverChecklistStore.instance;
      final first = dropOffParcel(id: 21);
      final second = dropOffParcel(id: 22, tracking: 'NVR-2600078-PH');

      await store.load(first);
      await store.toggle(first, HandoverChecklistItem.waybill);

      store.reset();
      await store.load(second);

      expect(store.stateFor(second).done, 0);
    });
  });

  group('drop-off screen', () {
    testWidgets('shows the real hub, AWB, weight and COD amount', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HubDropoffScreen(
            parcel: dropOffParcel(
              product: product(),
              codAmount: 1250,
            ),
            onScan: () async {},
            onRefresh: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bay Sorting Station Hub'), findsOneWidget);
      expect(find.text('NVR-2600077-PH'), findsOneWidget);
      expect(find.text('Wrap Midi Dress — Rosewood'), findsOneWidget);
      expect(find.text('Apparel (0.65 kg)'), findsOneWidget);
      expect(find.text('COD Parcel · ₱1,250.00'), findsOneWidget);
      expect(find.text('Bay'), findsOneWidget);

      // Nothing from the design mock is hard-coded.
      expect(find.text('Santa Cruz Station Hub #0482'), findsNothing);
      expect(find.text('Ria Station Ops'), findsNothing);
      expect(find.text('Inbound Bay 4'), findsNothing);
    });

    testWidgets('waits for the station hub scan instead of asking the rider',
        (tester) async {
      var scans = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: HubDropoffScreen(
            parcel: dropOffParcel(product: product()),
            onScan: () async => scans++,
            onRefresh: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The rider no longer scans the hub QR; the station hub scans the
      // waybill and the rider screen waits for that scan.
      expect(
        find.text(
          'Waiting for Bay Sorting Station Hub to scan this parcel',
        ),
        findsOneWidget,
      );
      expect(find.text('Scan Hub Receiving QR & Drop-off'), findsNothing);
      expect(scans, 0);

      // The checklist is still there and still ticks.
      for (final item in HandoverChecklistItem.values) {
        final label = find.text(item.label);
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        await tester.tap(label);
        await tester.pumpAndSettle();
      }

      expect(find.text('3 of 3 Done'), findsOneWidget);
      expect(scans, 0);
    });

    testWidgets('contact and navigate are off when the hub has no details',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HubDropoffScreen(
            parcel: dropOffParcel(
              product: product(),
              hub: const RiderHub(name: 'Bay Sorting Station Hub'),
            ),
            onScan: () async {},
            onRefresh: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      ButtonStyleButton buttonWith(String label) => tester.widget<ButtonStyleButton>(
        find
            .ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate(
                (widget) => widget is ButtonStyleButton,
              ),
            )
            .first,
      );

      expect(buttonWith('Contact Hub').onPressed, isNull);
      expect(buttonWith('Navigate').onPressed, isNull);
      expect(
        find.text('No hub phone number is saved yet, so calling is off.'),
        findsOneWidget,
      );
      expect(
        find.text('No hub address is saved yet, so navigation is off.'),
        findsOneWidget,
      );
    });

    testWidgets('long names and a long waybill fit a small phone',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: HubDropoffScreen(
            parcel: dropOffParcel(
              tracking: 'NVR-2600077-PH-EXTRA-LONG-WAYBILL-CODE-01',
              product: product(
                name:
                    'Wrap Midi Dress in Rosewood with a very long product name',
              ),
              hub: const RiderHub(
                name: 'Santa Cruz Central Sorting Station Hub and Intake',
                address: '45 Rizal Avenue, Poblacion, Santa Cruz',
                municipality: 'Santa Cruz',
                phone: '0917 555 0100',
                manager: 'Station Manager',
                status: 'active',
              ),
              codAmount: 1250,
            ),
            onScan: () async {},
            onRefresh: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'Waiting for Santa Cruz Central Sorting Station Hub and Intake '
          'to scan this parcel',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a parcel without a hub says so and offers a retry',
        (tester) async {
      var refreshes = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: HubDropoffScreen(
            parcel: RiderParcel(
              id: 31,
              tracking: 'NVR-2600079-PH',
              assignment: 'pickup',
              seller: 'Wrap Midi Store',
              sellerAddress: '12 Seller Lane',
              buyer: 'Buyer Person',
              address: '8 Mabini Street',
              items: '1 parcel',
              fee: 50,
              etaLabel: 'Assigned 2:15 PM',
              stage: RiderStage.onTheWayToHub,
              statusName: 'on_the_way_to_hub',
              statusLabel: 'In Transit to Hub',
            ),
            onScan: () async {},
            onRefresh: () async => refreshes++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('The target station is not available yet'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(refreshes, 1);
    });
  });
}
