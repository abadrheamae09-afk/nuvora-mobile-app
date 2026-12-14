import 'package:flutter_test/flutter_test.dart';
import 'package:nuvora_app/core/data/rider_work.dart';
import 'package:nuvora_app/core/maps/route_plan.dart';

RiderParcel parcel({
  String statusName = '',
  RiderStage stage = RiderStage.forDelivery,
  String assignment = 'delivery',
  double? sellerLatitude,
  double? sellerLongitude,
  double? buyerLatitude,
  double? buyerLongitude,
}) {
  return RiderParcel(
    id: 7,
    tracking: 'NV-7',
    assignment: assignment,
    seller: 'Maria Store',
    sellerAddress: '12 Mabini St, Poblacion, Lucena, Quezon',
    buyer: 'Juan Dela Cruz',
    address: '48 Rizal Ave, Ibabang Dupay, Lucena, Quezon',
    items: '1 parcel',
    fee: 0,
    etaLabel: '',
    stage: stage,
    statusName: statusName,
    sellerLatitude: sellerLatitude,
    sellerLongitude: sellerLongitude,
    buyerLatitude: buyerLatitude,
    buyerLongitude: buyerLongitude,
  );
}

void main() {
  test('before pickup the rider is routed to the seller', () {
    for (final status in ['ready_for_pickup', 'for_delivery']) {
      final plan = getDestinationByStatus(parcel(statusName: status));

      expect(plan.hasDestination, isTrue, reason: status);
      expect(plan.destination!.stop, RouteStop.seller, reason: status);
      expect(plan.destination!.name, 'Maria Store', reason: status);
      expect(
        plan.destination!.address,
        '12 Mabini St, Poblacion, Lucena, Quezon',
        reason: status,
      );
    }
  });

  test('after pickup the rider is routed to the buyer', () {
    final cases = {
      'on_the_way_to_hub': RiderStage.onTheWayToHub,
      'on_the_way_to_buyer': RiderStage.onTheWayToBuyer,
      'delivery_failed': RiderStage.deliveryFailed,
    };

    cases.forEach((status, stage) {
      final plan = getDestinationByStatus(
        parcel(statusName: status, stage: stage),
      );

      expect(plan.hasDestination, isTrue, reason: status);
      expect(plan.destination!.stop, RouteStop.buyer, reason: status);
      expect(plan.destination!.name, 'Juan Dela Cruz', reason: status);
      expect(
        plan.destination!.address,
        '48 Rizal Ave, Ibabang Dupay, Lucena, Quezon',
        reason: status,
      );
    });
  });

  test('delivered and cancelled parcels have no route', () {
    final delivered = getDestinationByStatus(
      parcel(statusName: 'delivered', stage: RiderStage.delivered),
    );
    final cancelled = getDestinationByStatus(
      parcel(statusName: 'cancelled', stage: RiderStage.delivered),
    );

    expect(delivered.hasDestination, isFalse);
    expect(delivered.blockedFor, RouteBlockedFor.delivered);
    expect(delivered.message, isNotEmpty);

    expect(cancelled.hasDestination, isFalse);
    expect(cancelled.blockedFor, RouteBlockedFor.cancelled);
    expect(cancelled.message, isNotEmpty);
  });

  test('linehaul has no pin yet, and does not fall back to the buyer', () {
    final plan = getDestinationByStatus(
      parcel(statusName: 'linehaul', stage: RiderStage.linehaul),
    );

    expect(plan.hasDestination, isFalse);
    expect(plan.blockedFor, RouteBlockedFor.linehaul);
  });

  test('payloads without a status string still use the parsed stage', () {
    expect(
      getDestinationByStatus(
        parcel(stage: RiderStage.readyForPickup),
      ).destination!.stop,
      RouteStop.seller,
    );
    expect(
      getDestinationByStatus(
        parcel(stage: RiderStage.onTheWayToBuyer),
      ).destination!.stop,
      RouteStop.buyer,
    );
  });

  test('coordinates from the order are carried onto the destination', () {
    final plan = getDestinationByStatus(
      parcel(
        statusName: 'on_the_way_to_buyer',
        stage: RiderStage.onTheWayToBuyer,
        sellerLatitude: 13.9,
        sellerLongitude: 121.6,
        buyerLatitude: 14.1,
        buyerLongitude: 121.7,
      ),
    );

    expect(plan.destination!.hasCoordinates, isTrue);
    expect(plan.destination!.latitude, 14.1);
    expect(plan.destination!.longitude, 121.7);
  });
}
