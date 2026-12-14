import '../data/rider_work.dart';

/// Which end of the parcel run the rider is heading to.
enum RouteStop { seller, buyer }

/// One side of an order the rider can be routed to: the seller (store or
/// Station Hub pickup point) or the buyer (drop-off).
class RouteDestination {
  const RouteDestination({
    required this.stop,
    required this.name,
    required this.address,
    this.latitude,
    this.longitude,
  });

  final RouteStop stop;
  final String name;
  final String address;

  /// Coordinates sent with the order, when the server has them. Null when the
  /// payload carries no coordinates, so the address is geocoded instead.
  final double? latitude;
  final double? longitude;

  bool get isSeller => stop == RouteStop.seller;

  bool get hasCoordinates => latitude != null && longitude != null;

  String get label => isSeller ? 'Seller' : 'Buyer';

  String get stopLabel => isSeller ? 'Pickup' : 'Drop-off';

  String get trimmedAddress => address.trim();

  String get safeName => name.trim().isEmpty ? label : name.trim();
}

/// Why the rider has no destination to draw.
enum RouteBlockedFor {
  /// The parcel is already handed over.
  delivered,

  /// The order was cancelled.
  cancelled,

  /// A hub-to-hub transfer: there is no seller/buyer pin for it yet.
  linehaul,
}

/// The outcome of reading an order's status: a destination to route to, or a
/// friendly message when there is none.
class RoutePlan {
  const RoutePlan({this.destination, this.blockedFor, this.message = ''});

  final RouteDestination? destination;
  final RouteBlockedFor? blockedFor;
  final String message;

  bool get hasDestination => destination != null;
}

/// The destination the rider must head to right now, chosen from the order
/// status so the rider never has to pick.
///
/// The status names below are the ones `GET /api/rider/parcels` already sends
/// in the `stage` field, so nothing on the server has to change:
///
/// * before pickup — `ready_for_pickup`, `for_delivery` → the **seller**
/// * after pickup  — `on_the_way_to_hub`, `on_the_way_to_buyer`,
///   `delivery_failed` → the **buyer**
/// * `delivered` / `cancelled` → no route, only a friendly message
/// * `linehaul` → a hub-to-hub transfer, which has no pin yet
///
/// Every status decision lives in this one function, so a new status name
/// only has to be added here.
RoutePlan getDestinationByStatus(RiderParcel order) {
  switch (order.statusName.toLowerCase()) {
    // ── Before pickup: the seller / pickup point ──
    case 'ready_for_pickup':
    case 'for_delivery':
    case 'preparing':
    case 'accepted':
      return RoutePlan(destination: sellerDestination(order));

    // ── After pickup: the buyer ──
    case 'on_the_way_to_hub':
    case 'on_the_way_to_buyer':
    case 'picked_up':
    case 'out_for_delivery':
    case 'delivery_failed':
      return RoutePlan(destination: buyerDestination(order));

    // ── Nothing to drive to ──
    case 'delivered':
    case 'completed':
      return const RoutePlan(
        blockedFor: RouteBlockedFor.delivered,
        message: 'This parcel is already delivered, so there is no route left '
            'to show.',
      );
    case 'cancelled':
    case 'canceled':
      return const RoutePlan(
        blockedFor: RouteBlockedFor.cancelled,
        message: 'This order was cancelled, so there is no route to show.',
      );
    case 'linehaul':
      return const RoutePlan(
        blockedFor: RouteBlockedFor.linehaul,
        message: 'Truck linehaul transfers go to another hub, which has no map '
            'pin yet.',
      );
  }

  // Older payloads can arrive without the raw status string; the parsed
  // [RiderStage] says the same thing.
  return switch (order.stage) {
    RiderStage.readyForPickup ||
    RiderStage.forDelivery => RoutePlan(destination: sellerDestination(order)),
    RiderStage.onTheWayToHub ||
    RiderStage.onTheWayToBuyer ||
    RiderStage.deliveryFailed => RoutePlan(
      destination: buyerDestination(order),
    ),
    RiderStage.linehaul => const RoutePlan(
      blockedFor: RouteBlockedFor.linehaul,
      message: 'Truck linehaul transfers go to another hub, which has no map '
          'pin yet.',
    ),
    RiderStage.delivered => const RoutePlan(
      blockedFor: RouteBlockedFor.delivered,
      message: 'This parcel is already delivered, so there is no route left '
          'to show.',
    ),
  };
}

RouteDestination sellerDestination(RiderParcel order) => RouteDestination(
  stop: RouteStop.seller,
  name: order.seller,
  address: order.sellerAddress,
  latitude: order.sellerLatitude,
  longitude: order.sellerLongitude,
);

RouteDestination buyerDestination(RiderParcel order) => RouteDestination(
  stop: RouteStop.buyer,
  name: order.buyer,
  address: order.address,
  latitude: order.buyerLatitude,
  longitude: order.buyerLongitude,
);
