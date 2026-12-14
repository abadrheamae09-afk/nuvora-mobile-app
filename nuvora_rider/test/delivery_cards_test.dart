import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nuvora_app/core/data/delivery_seen.dart';
import 'package:nuvora_app/core/data/delivery_time.dart';
import 'package:nuvora_app/core/data/rider_work.dart';

RiderParcel parcel({
  required int id,
  RiderStage stage = RiderStage.forDelivery,
  String assignment = 'delivery',
  DateTime? sentAt,
  String etaLabel = '',
  double? cash,
}) {
  return RiderParcel(
    id: id,
    tracking: 'NV-$id',
    assignment: assignment,
    seller: 'Station Hub',
    sellerAddress: 'Hub address',
    buyer: 'Buyer $id',
    address: 'Buyer address',
    items: '1 parcel',
    fee: 0,
    etaLabel: etaLabel,
    stage: stage,
    cashToCollect: cash,
    sentAt: sentAt,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('new delivery ordering', () {
    test('newest assigned time first, higher id breaks a tie', () {
      final list = [
        parcel(id: 1, sentAt: DateTime.utc(2026, 11, 12, 2)),
        parcel(id: 2, sentAt: DateTime.utc(2026, 11, 12, 3)),
        parcel(id: 5, sentAt: DateTime.utc(2026, 11, 12, 3)),
        parcel(id: 9, sentAt: null),
      ];

      final sorted = sortNewDeliveries(list);

      expect(sorted.map((item) => item.id), [5, 2, 1, 9]);
    });

    test('an assigned timestamp beats a missing one', () {
      final list = [
        parcel(id: 7, sentAt: null),
        parcel(id: 3, sentAt: DateTime.utc(2026, 11, 12, 1)),
      ];

      expect(sortNewDeliveries(list).first.id, 3);
    });

    test('only unstarted assignments count as new', () {
      expect(
        parcel(id: 1, stage: RiderStage.readyForPickup).isNewAssignment,
        isTrue,
      );
      expect(
        parcel(id: 2, stage: RiderStage.forDelivery).isNewAssignment,
        isTrue,
      );
      expect(parcel(id: 3, stage: RiderStage.linehaul).isNewAssignment, isTrue);
      expect(
        parcel(id: 4, stage: RiderStage.onTheWayToBuyer).isNewAssignment,
        isFalse,
      );
      expect(
        parcel(id: 5, stage: RiderStage.delivered).isNewAssignment,
        isFalse,
      );
      expect(
        parcel(id: 6, stage: RiderStage.deliveryFailed).isNewAssignment,
        isFalse,
      );
    });
  });

  group('Philippine time labels', () {
    test('today shows a clock time', () {
      final assigned = DateTime.utc(2026, 11, 12, 6, 15); // 2:15 PM PH
      final now = DateTime.utc(2026, 11, 12, 6, 18); // 2:18 PM PH

      expect(phAssignedLabel(assigned, now: now), 'Assigned 2:15 PM');
      expect(phTimeAgo(assigned, now: now), '3 min ago');
    });

    test('older parcels show a date and time in Philippine time', () {
      final assigned = DateTime.utc(2026, 11, 12, 6, 15); // 2:15 PM PH
      final now = DateTime.utc(2026, 11, 13, 1); // 9:00 AM PH next day

      expect(phAssignedLabel(assigned, now: now), 'Assigned 12 Nov, 2:15 PM');
    });

    test('a UTC instant is converted to Philippine time', () {
      // 06:15 UTC is 2:15 PM in the Philippines.
      final assigned = DateTime.utc(2026, 11, 12, 6, 15);
      expect(phTimeLabel(assigned, now: assigned), '2:15 PM');
    });

    test('the hub assigned-clock label becomes a real instant', () {
      final now = DateTime.utc(2026, 11, 12, 6, 18); // 2:18 PM PH
      final instant = parseAssignedLabel('Assigned 2:15 PM', now: now);

      expect(instant, DateTime.utc(2026, 11, 12, 6, 15));
    });

    test('a future-looking clock time is treated as yesterday', () {
      final now = DateTime.utc(2026, 11, 12, 0, 30); // 8:30 AM PH
      final instant = parseAssignedLabel('Assigned 2:15 PM', now: now);

      expect(instant, DateTime.utc(2026, 11, 11, 6, 15));
    });

    test('a due label is not mistaken for an assigned time', () {
      expect(parseAssignedLabel('Due 5:00 PM'), isNull);
      expect(parseAssignedLabel(''), isNull);
    });
  });

  group('seen state on the device', () {
    test('an opened assignment stays seen after a reload', () async {
      final seen = DeliverySeenStore.instance;
      const scope = 'test-rider-77';

      await seen.load(riderScope: scope);
      final key = seen.keyFor('delivery', 42);
      expect(seen.isSeen(key), isFalse);

      await seen.markSeen(key);
      expect(seen.isSeen(key), isTrue);

      // Reloading the same rider reads the persisted mark back.
      await seen.load(riderScope: 'another-rider');
      expect(seen.isSeen(key), isFalse);
      await seen.load(riderScope: scope);
      expect(seen.isSeen(key), isTrue);
    });

    test('seen marks are scoped to one rider', () async {
      final seen = DeliverySeenStore.instance;

      await seen.load(riderScope: 'rider-a');
      final key = seen.keyFor('delivery', 8);
      await seen.markSeen(key);

      await seen.load(riderScope: 'rider-b');
      expect(seen.isSeen(key), isFalse);
    });
  });
}
