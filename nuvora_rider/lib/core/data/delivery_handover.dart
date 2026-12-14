import 'package:flutter/foundation.dart';

import '../api/rider_api.dart';
import 'buyer_contact.dart';

/// Everything the Phase 4 handover and the Delivered filter read.
///
/// Every value arrives from the rider API. A field the server does not send
/// stays empty or null, and the screens hide that row instead of inventing a
/// value.

/// One product line with the real SKU, size and handling flags.
class ParcelExtraLine {
  const ParcelExtraLine({
    this.name = '',
    this.sku = '',
    this.qty = 1,
    this.category = '',
    this.weightKg,
    this.lengthCm,
    this.widthCm,
    this.heightCm,
    this.fragile = false,
  });

  final String name;
  final String sku;
  final int qty;
  final String category;
  final double? weightKg;
  final double? lengthCm;
  final double? widthCm;
  final double? heightCm;
  final bool fragile;

  /// `20 × 15 × 5 cm` when all three sides are known, otherwise null.
  String? get dimensions {
    final l = lengthCm;
    final w = widthCm;
    final h = heightCm;
    if (l == null || w == null || h == null) return null;
    return '${_number(l)} × ${_number(w)} × ${_number(h)} cm';
  }

  /// `Fragile` / `Standard handling`, from the product's own flag.
  String get handling => fragile ? 'Fragile' : 'Standard handling';

  static String _number(double value) =>
      value == value.roundToDouble() ? '${value.round()}' : '$value';

  static ParcelExtraLine fromJson(Map<String, dynamic> data) {
    double? number(dynamic value) => double.tryParse('${value ?? ''}');

    return ParcelExtraLine(
      name: data['name']?.toString() ?? '',
      sku: data['sku']?.toString() ?? '',
      qty: int.tryParse('${data['qty'] ?? ''}') ?? 1,
      category: data['category']?.toString() ?? '',
      weightKg: number(data['weight_kg']),
      lengthCm: number(data['length_cm']),
      widthCm: number(data['width_cm']),
      heightCm: number(data['height_cm']),
      fragile: data['fragile'] == true,
    );
  }
}

/// The seller, the buyer and the package detail of one active parcel.
class ParcelExtras {
  const ParcelExtras({
    this.sellerName = '',
    this.sellerPhone = '',
    this.buyerName = '',
    this.buyerPhone = '',
    this.lines = const [],
  });

  final String sellerName;
  final String sellerPhone;
  final String buyerName;
  final String buyerPhone;
  final List<ParcelExtraLine> lines;

  static ParcelExtras fromJson(Map<String, dynamic> data) {
    Map<String, dynamic> block(dynamic value) =>
        value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

    final seller = block(data['seller']);
    final buyer = block(data['buyer']);

    return ParcelExtras(
      sellerName: seller['name']?.toString() ?? '',
      sellerPhone: seller['phone']?.toString() ?? '',
      buyerName: buyer['name']?.toString() ?? '',
      buyerPhone: buyer['phone']?.toString() ?? '',
      lines: (data['items'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((row) => ParcelExtraLine.fromJson(Map<String, dynamic>.from(row)))
          .toList(),
    );
  }
}

/// One parcel the rider already delivered.
class DeliveredParcel {
  const DeliveredParcel({
    required this.id,
    required this.tracking,
    this.product = '',
    this.buyer = '',
    this.deliveredAt,
    this.codCollected,
    this.isCod = false,
    this.hasPhoto = false,
    this.hasSignature = false,
  });

  final int id;
  final String tracking;
  final String product;
  final String buyer;
  final DateTime? deliveredAt;
  final double? codCollected;
  final bool isCod;
  final bool hasPhoto;
  final bool hasSignature;

  static DeliveredParcel fromJson(Map<String, dynamic> data) {
    final cash = data['cod_collected'];

    return DeliveredParcel(
      id: int.tryParse('${data['id'] ?? ''}') ?? 0,
      tracking: data['tracking']?.toString() ?? '',
      product: data['product']?.toString() ?? '',
      buyer: data['buyer']?.toString() ?? '',
      deliveredAt: DateTime.tryParse(data['delivered_at']?.toString() ?? ''),
      codCollected: cash == null ? null : double.tryParse('$cash'),
      isCod: data['is_cod'] == true,
      hasPhoto: data['has_photo'] == true,
      hasSignature: data['has_signature'] == true,
    );
  }
}

/// One line of the read-only delivery timeline.
class DeliveredEvent {
  const DeliveredEvent({required this.status, this.at});

  final String status;
  final DateTime? at;
}

/// The read-only summary of one delivered parcel.
class DeliveredSummary {
  const DeliveredSummary({
    required this.id,
    required this.tracking,
    this.product = '',
    this.buyer = '',
    this.deliveredAt,
    this.codCollected,
    this.isCod = false,
    this.photoUrl,
    this.signatureUrl,
    this.recipientName = '',
    this.amountReceived,
    this.changeReturned,
    this.capturedAt,
    this.events = const [],
  });

  final int id;
  final String tracking;
  final String product;
  final String buyer;
  final DateTime? deliveredAt;
  final double? codCollected;
  final bool isCod;
  final String? photoUrl;
  final String? signatureUrl;
  final String recipientName;
  final double? amountReceived;
  final double? changeReturned;
  final DateTime? capturedAt;
  final List<DeliveredEvent> events;

  static DeliveredSummary fromJson(Map<String, dynamic> data) {
    final parcel = data['parcel'] is Map
        ? Map<String, dynamic>.from(data['parcel'] as Map)
        : <String, dynamic>{};
    final handover = parcel['handover'] is Map
        ? Map<String, dynamic>.from(parcel['handover'] as Map)
        : <String, dynamic>{};

    double? money(dynamic value) =>
        value == null ? null : double.tryParse('$value');

    return DeliveredSummary(
      id: int.tryParse('${parcel['id'] ?? ''}') ?? 0,
      tracking: parcel['tracking']?.toString() ?? '',
      product: parcel['product']?.toString() ?? '',
      buyer: parcel['buyer']?.toString() ?? '',
      deliveredAt: DateTime.tryParse(parcel['delivered_at']?.toString() ?? ''),
      codCollected: money(parcel['cod_collected']),
      isCod: parcel['is_cod'] == true,
      photoUrl: handover['photo_url']?.toString().trim().isNotEmpty == true
          ? handover['photo_url'].toString()
          : (parcel['photo_url']?.toString().trim().isNotEmpty == true
                ? parcel['photo_url'].toString()
                : null),
      signatureUrl:
          handover['signature_url']?.toString().trim().isNotEmpty == true
          ? handover['signature_url'].toString()
          : null,
      recipientName: handover['recipient_name']?.toString() ?? '',
      amountReceived: money(handover['amount_received']),
      changeReturned: money(handover['change_returned']),
      capturedAt: DateTime.tryParse(handover['captured_at']?.toString() ?? ''),
      events: (parcel['timeline'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(
            (row) => DeliveredEvent(
              status: row['label']?.toString().trim().isNotEmpty == true
                  ? row['label'].toString()
                  : row['status']?.toString() ?? '',
              at: DateTime.tryParse(row['at']?.toString() ?? ''),
            ),
          )
          .where((event) => event.status.isNotEmpty)
          .toList(),
    );
  }
}

/// The change the rider hands back: received minus expected, never negative.
///
/// The rider never types this; it is calculated from the two real amounts.
double? changeToReturn(double? expected, double? received) {
  if (expected == null || received == null) return null;
  final change = received - expected;
  return change <= 0 ? 0 : double.parse(change.toStringAsFixed(2));
}

/// True when the amount received covers the parcel's COD total.
bool cashCoversTotal(double? expected, double? received) {
  if (expected == null) return true;
  if (received == null) return false;
  return received + 0.004 >= expected;
}

/// Loads the delivered list and records the Phase 4 handover.
class DeliveryFlowStore extends ChangeNotifier {
  DeliveryFlowStore._();

  static final DeliveryFlowStore instance = DeliveryFlowStore._();

  final List<DeliveredParcel> _delivered = [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  List<DeliveredParcel> get delivered => List.unmodifiable(_delivered);
  int get deliveredCount => _delivered.length;
  bool get isLoading => _loading;
  bool get hasLoaded => _loaded;
  String? get error => _error;

  /// Package detail for the Phase 1 pickup screen.
  Future<ParcelExtras?> extras(String tracking) async {
    try {
      return ParcelExtras.fromJson(await RiderApi.instance.parcelExtras(tracking));
    } catch (_) {
      // The card simply hides the rows it could not read.
      return null;
    }
  }

  Future<void> refreshDelivered() async {
    if (_loading) return;

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await RiderApi.instance.deliveredParcels();
      _delivered
        ..clear()
        ..addAll(
          (data['delivered'] as List<dynamic>? ?? [])
              .whereType<Map>()
              .map((row) => DeliveredParcel.fromJson(
                Map<String, dynamic>.from(row),
              )),
        );
      _loaded = true;
    } on RiderApiException catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'Could not load your delivered parcels. Check your connection.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<DeliveredSummary?> summary(int deliveryId) async {
    try {
      return DeliveredSummary.fromJson(
        await RiderApi.instance.deliveredSummary(deliveryId),
      );
    } catch (_) {
      return null;
    }
  }

  /// Sends the whole Phase 4 handover once.
  ///
  /// Returns the server's message on success and throws a readable message on
  /// failure, so the screen can keep the photo and the signature and offer a
  /// retry.
  Future<String> completeHandover({
    required int deliveryId,
    required String recipientName,
    required String photoPath,
    required String signaturePath,
    double? cashReceived,
    double? latitude,
    double? longitude,
    DateTime? capturedAt,
  }) async {
    final data = await RiderApi.instance.submitHandover(
      deliveryId: deliveryId,
      recipientName: recipientName,
      photoPath: photoPath,
      signaturePath: signaturePath,
      cashReceived: cashReceived,
      latitude: latitude,
      longitude: longitude,
      capturedAt: capturedAt,
    );

    await refreshDelivered();
    return data['message']?.toString() ?? 'Parcel delivered.';
  }

  /// Clears everything when the rider signs out.
  void reset() {
    _delivered.clear();
    _loading = false;
    _loaded = false;
    _error = null;
    notifyListeners();
  }
}

/// `₱1,250.00` for the cards on the Delivered tab.
String deliveredCash(double? value) =>
    value == null ? '' : pesoLabel(value);
