import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/rider_api.dart';
import '../../core/data/delivery_handover.dart';
import '../../core/data/delivery_time.dart';
import '../../core/data/rider_work.dart';
import '../scanner/parcel_scanner_screen.dart';
import 'delivered_summary_screen.dart';
import 'delivery_detail_screen.dart';
import 'delivery_handover_screen.dart';

const double _radius = 16;

/// Colours taken from the redesign (stitch_mobile_app_redesign).
class _Palette {
  static const forest = Color(0xFF143224);
  static const forestEnd = Color(0xFF0B2619);
  static const forestDeep = Color(0xFF001D10);
  static const secondary = Color(0xFF006C49);
  static const mint = Color(0xFF6FFBBE);
  static const mintInk = Color(0xFF005236);
  static const mintStrong = Color(0xFFA7F3D0);
  static const background = Color(0xFFF3FCF5);
  static const surfaceLow = Color(0xFFEDF6EF);
  static const surface = Color(0xFFE7F0E9);
  static const border = Color(0xFFDCE5DE);
  static const ink = Color(0xFF151D19);
  static const inkVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const onForestMuted = Color(0xFF9DB9A9);
  static const blue = Color(0xFF2563EB);
  static const blueSoft = Color(0xFFE3EDFF);
  static const warnBg = Color(0xFFFFF6E0);
  static const warnInk = Color(0xFF8A5A00);
  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
}

/// Filter chips offered above the parcel list.
const _filters = [
  'All',
  'Pickup',
  'On the way',
  'Delivery',
  'Failed',
  'Delivered',
];

/// How the parcel list is ordered. `newest` keeps the order from the hub.
enum _SortMode { newest, tracking, seller }

/// What the sort & filter sheet hands back.
class _ParcelOptions {
  const _ParcelOptions({required this.sort, required this.codOnly});

  final _SortMode sort;
  final bool codOnly;
}

/// The rider's assigned parcels, grouped by the stage each parcel is in.
class ParcelsScreen extends StatefulWidget {
  const ParcelsScreen({super.key});

  @override
  State<ParcelsScreen> createState() => _ParcelsScreenState();
}

class _ParcelsScreenState extends State<ParcelsScreen>
    with WidgetsBindingObserver {
  final _store = RiderWorkStore.instance;
  String _activeFilter = 'All';

  // Search and sort/filter options (applied before the status pills).
  final _searchCtrl = TextEditingController();
  String _query = '';
  _SortMode _sort = _SortMode.newest;
  bool _codOnly = false;

  final _scroll = ScrollController();

  // Polls the Station Hub while the app is open so a new assignment shows up
  // without the rider pulling to refresh.
  Timer? _poll;
  bool _appActive = true;
  Set<String> _knownNew = <String>{};
  bool _knownNewReady = false;
  int _newArrivals = 0;
  final Set<String> _highlight = <String>{};
  final Set<String> _busy = <String>{};

  // Arrivals that are held back while the rider is scrolled down, so inserting
  // them on top cannot shift the list under their thumb.
  final Set<String> _deferredNew = <String>{};

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The list is read from the Station Hub API, so ask for it when the tab is
    // first built instead of showing anything local. The Delivered filter has
    // its own fetch so it never mixes with the active list.
    _store.refreshParcels();
    DeliveryFlowStore.instance.refreshDelivered();
    _poll = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _pollForNewDeliveries(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
  }

  String _keyOf(RiderParcel parcel) => '${parcel.assignment}:${parcel.id}';

  Future<void> _pollForNewDeliveries() async {
    if (!_appActive || _store.isLoading || !_store.hasLoaded) return;

    await _store.refreshParcels();
    if (!mounted) return;

    final current = _store.parcels
        .where((parcel) => parcel.isNewAssignment)
        .map(_keyOf)
        .toSet();
    final added = current.difference(_knownNew);
    _knownNew = current;
    final atTop = !_scroll.hasClients || _scroll.offset <= 80;

    if (added.isEmpty) {
      // The rider scrolled back up, so any held-back arrivals can come in.
      if (atTop && _deferredNew.isNotEmpty) {
        setState(() {
          _highlight.addAll(_deferredNew);
          _deferredNew.clear();
          _newArrivals = 0;
        });
      }
      return;
    }

    if (!atTop) {
      setState(() {
        _deferredNew.addAll(added);
        _newArrivals += added.length;
      });
      return;
    }

    setState(() {
      _highlight.addAll(added);
      _deferredNew.clear();
      _newArrivals = 0;
    });

    // The highlight is brief; the card keeps its New tag until it is opened.
    Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _highlight.removeAll(added));
    });
  }

  void _showNewArrivals() {
    final revealed = _deferredNew.toList();
    setState(() {
      _newArrivals = 0;
      _highlight.addAll(revealed);
      _deferredNew.clear();
    });

    if (_scroll.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    }

    Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _highlight.removeAll(revealed));
    });
  }

  // ---------------------------------------------------------------------------
  // Logic & routing: unchanged from the original screen.
  // ---------------------------------------------------------------------------

  bool _matches(RiderParcel parcel, String filter) => switch (filter) {
    'Pickup' => parcel.stage == RiderStage.readyForPickup,
    'On the way' =>
      parcel.stage == RiderStage.onTheWayToHub ||
          parcel.stage == RiderStage.onTheWayToBuyer,
    'Delivery' => parcel.stage == RiderStage.forDelivery,
    'Failed' => parcel.stage == RiderStage.deliveryFailed,
    // Delivered parcels live in their own fetch, never in the active list.
    'Delivered' => false,
    _ => true,
  };

  int _count(List<RiderParcel> parcels, String filter) =>
      parcels.where((parcel) => _matches(parcel, filter)).length;

  bool get _hasSearchOrOptions => _query.trim().isNotEmpty || _codOnly;

  bool get _hasCustomOptions => _sort != _SortMode.newest || _codOnly;

  /// Search text + cash-on-delivery switch + sort order.
  List<RiderParcel> _applyOptions(List<RiderParcel> parcels) {
    final query = _query.trim().toLowerCase();

    final result = parcels.where((parcel) {
      if (_codOnly && !parcel.isCod) return false;
      if (query.isEmpty) return true;
      final fields = <Object?>[
        parcel.tracking,
        parcel.labelCode,
        parcel.seller,
        parcel.buyer,
        parcel.address,
        parcel.sellerAddress,
        parcel.items,
      ];
      return fields.any(
        (field) => '${field ?? ''}'.toLowerCase().contains(query),
      );
    }).toList();

    switch (_sort) {
      case _SortMode.newest:
        break;
      case _SortMode.tracking:
        result.sort((a, b) => '${a.tracking}'.compareTo('${b.tracking}'));
      case _SortMode.seller:
        result.sort(
          (a, b) => '${a.seller}'.toLowerCase().compareTo(
            '${b.seller}'.toLowerCase(),
          ),
        );
    }
    return result;
  }

  void _clearSearchAndOptions() {
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _codOnly = false;
    });
  }

  Future<void> _openOptions() async {
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showModalBottomSheet<_ParcelOptions>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _OptionsSheet(
        initial: _ParcelOptions(sort: _sort, codOnly: _codOnly),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _sort = result.sort;
      _codOnly = result.codOnly;
    });
  }

  Future<void> _openDetails(RiderParcel parcel) async {
    // Opening the card counts as seeing it, so its New tag disappears.
    await _store.markParcelSeen(parcel);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DeliveryDetailScreen(parcel: parcel)),
    );
    if (mounted) setState(() {});
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Advances the parcel with the existing scannable action (`out_for_delivery`,
  /// `pickup`, `origin_arrival` or `hub_arrival`). No new status route.
  Future<void> _startOnTheWay(RiderParcel parcel) async {
    final key = _keyOf(parcel);
    if (_busy.contains(key)) return;

    final type = riderScanTypeFor(parcel);
    if (type == null || type == 'delivered') return;

    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => ParcelScannerScreen(
          expectedCode: parcel.tracking,
          expectedCodes: [parcel.labelCode],
          actionLabel: riderScanLabelFor(type),
        ),
      ),
    );
    if (!mounted || scanned == null) return;

    setState(() => _busy.add(key));
    try {
      await _store.completeScan(parcel, type);
      if (type == 'pickup') {
        await RiderApi.instance.sellerPickupNotice(parcel.tracking);
      }
      if (!mounted) return;
      _snack('Scan saved. Seller and buyer tracking is updated.');
    } on RiderApiException catch (error) {
      if (mounted) _snack(error.message);
    } catch (_) {
      if (mounted) {
        _snack('Could not save the scan. Check your connection and retry.');
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  /// Completes the delivery with the existing proof-of-delivery endpoint, after
  /// the rider confirms and fills the same proof the parcel page asks for.
  Future<void> _markDelivered(RiderParcel parcel) async {
    final key = _keyOf(parcel);
    if (_busy.contains(key) || parcel.stage != RiderStage.onTheWayToBuyer) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Mark as delivered?',
          style: TextStyle(
            color: _Palette.forestDeep,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Confirm that ${parcel.tracking} was handed to the buyer. This is '
          'shared with the seller, the buyer and your Station Hub.',
          style: const TextStyle(color: _Palette.inkVariant, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: _Palette.outline),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: _Palette.secondary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // Phase 4 owns the whole handover: the cash, the photo, the signature and
    // the single request that completes the delivery.
    final completed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DeliveryHandoverScreen(
          parcel: parcel,
          onIssue: () async {
            Navigator.pop(context);
            await _openProblems(parcel);
          },
          onReschedule: () async {
            Navigator.pop(context);
            await _openProblems(parcel);
          },
        ),
      ),
    );
    if (!mounted) return;

    if (completed == true) {
      setState(() => _busy.remove(key));
      _snack(
        'Delivered. The buyer, the seller and your Station Hub now show this '
        'parcel as delivered.',
      );
    }
  }

  /// Reuses the parcel page's existing failed-attempt, reschedule and issue
  /// flows instead of building a second problem system.
  Future<void> _openProblems(RiderParcel parcel) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DeliveryDetailScreen(parcel: parcel)),
    );
    if (mounted) setState(() {});
  }

  // ── Delivered filter ──────────────────────────────────────────────────────
  Widget _buildDeliveredList() {
    final flow = DeliveryFlowStore.instance;
    final delivered = flow.delivered;

    if (flow.isLoading && !flow.hasLoaded) {
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, _) => Container(
          height: 108,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(_radius),
            border: Border.all(color: _Palette.border),
          ),
        ),
      );
    }

    if (flow.error != null && delivered.isEmpty) {
      return RefreshIndicator(
        color: _Palette.secondary,
        onRefresh: flow.refreshDelivered,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 110),
          children: [
            _deliveredMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Delivered list unavailable',
              message: flow.error!,
              retry: flow.refreshDelivered,
            ),
          ],
        ),
      );
    }

    if (delivered.isEmpty) {
      return RefreshIndicator(
        color: _Palette.secondary,
        onRefresh: flow.refreshDelivered,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 110),
          children: [
            _deliveredMessage(
              icon: Icons.inventory_2_outlined,
              title: 'No delivered parcels yet',
              message:
                  'Parcels you hand to a buyer will appear here, newest first.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: _Palette.secondary,
      onRefresh: flow.refreshDelivered,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          110 + MediaQuery.of(context).padding.bottom,
        ),
        itemCount: delivered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, index) => _DeliveredCard(
          parcel: delivered[index],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DeliveredSummaryScreen(
                deliveryId: delivered[index].id,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _deliveredMessage({
    required IconData icon,
    required String title,
    required String message,
    Future<void> Function()? retry,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: _Palette.border),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: _Palette.surfaceLow,
            child: Icon(icon, color: _Palette.secondary, size: 28),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _Palette.ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (retry != null) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: retry,
              style: TextButton.styleFrom(
                foregroundColor: _Palette.secondary,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              child: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Design
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Palette.background,
        body: ListenableBuilder(
          listenable: Listenable.merge([
            _store,
            DeliveryFlowStore.instance,
          ]),
          builder: (context, _) {
            final parcels = _store.parcels;
            // Search / COD / sort first, then the status pills on top.
            final base = _applyOptions(parcels);
            // The Delivered chip is always offered, so its empty state can say
            // there is nothing yet instead of the chip silently disappearing.
            final filters = _filters
                .where(
                  (filter) =>
                      filter == 'All' ||
                      filter == 'Delivered' ||
                      _count(parcels, filter) > 0,
                )
                .toList();
            final active = filters.contains(_activeFilter)
                ? _activeFilter
                : 'All';
            final visible = base
                .where((parcel) => _matches(parcel, active))
                .toList();

            // Remember the assignments already on screen, so polling can tell
            // a genuinely new parcel from a rebuilt list.
            if (!_knownNewReady && _store.hasLoaded) {
              _knownNew = parcels
                  .where((parcel) => parcel.isNewAssignment)
                  .map(_keyOf)
                  .toSet();
              _knownNewReady = true;
            }

            return Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(parcels),
                    const SizedBox(height: 16),
                    _buildSearchBar(),
                    const SizedBox(height: 12),
                    if (filters.length > 1)
                      _buildFilters(filters, base, active),
                    const SizedBox(height: 12),
                    Expanded(
                      child: active == 'Delivered'
                          ? _buildDeliveredList()
                          : _buildList(visible),
                    ),
                  ],
                ),
                if (_newArrivals > 0)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 100 + MediaQuery.of(context).padding.bottom,
                    child: _NewArrivalsBanner(
                      count: _newArrivals,
                      onTap: _showNewArrivals,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Deep forest header: title + summary ───────────────────────────────────
  Widget _buildHeader(List<RiderParcel> parcels) {
    final topInset = MediaQuery.of(context).padding.top;

    const radius = BorderRadius.only(
      bottomLeft: Radius.circular(36),
      bottomRight: Radius.circular(36),
    );

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_Palette.forest, _Palette.forestEnd],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x2E001D10),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Concentric rings for optical depth.
          const Positioned(
            right: -64,
            top: -64,
            child: _Ring(size: 224, alpha: 13),
          ),
          const Positioned(
            right: -24,
            top: -24,
            child: _Ring(size: 144, alpha: 26),
          ),
          const Positioned(
            left: 90,
            bottom: -110,
            child: _Glow(size: 250, color: Color(0x146FFBBE)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, topInset + 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Deliveries',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${parcels.length} ${parcels.length == 1 ? 'parcel' : 'parcels'} in your list',
                  style: const TextStyle(
                    color: _Palette.onForestMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(26),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withAlpha(26)),
                  ),
                  child: Row(
                    children: [
                      _SummaryItem(
                        value: '${_count(parcels, 'Pickup')}',
                        label: 'Pickup',
                        accent: true,
                      ),
                      const _SummaryDivider(),
                      _SummaryItem(
                        value: '${_count(parcels, 'On the way')}',
                        label: 'On the way',
                      ),
                      const _SummaryDivider(),
                      _SummaryItem(
                        value: '${_count(parcels, 'Delivery')}',
                        label: 'Delivery',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Search field + sort/filter button ─────────────────────────────────────
  Widget _buildSearchBar() {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: BorderSide(color: color, width: width),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value),
                style: const TextStyle(
                  color: _Palette.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  hintText: 'Search order ID, seller or destination…',
                  hintStyle: const TextStyle(
                    color: _Palette.outline,
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: _Palette.outline,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: _Palette.outline,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: border(_Palette.border),
                  enabledBorder: border(_Palette.border),
                  focusedBorder: border(_Palette.secondary, 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Sort and filter',
            child: Tooltip(
              message: 'Sort and filter',
              child: Material(
                color: _hasCustomOptions ? _Palette.secondary : Colors.white,
                shape: CircleBorder(
                  side: BorderSide(
                    color: _hasCustomOptions
                        ? _Palette.secondary
                        : _Palette.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _openOptions,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: _hasCustomOptions ? Colors.white : _Palette.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(
    List<String> filters,
    List<RiderParcel> parcels,
    String active,
  ) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final filter = filters[index];
          final isActive = filter == active;

          return GestureDetector(
            onTap: () {
              if (filter == active) return;
              HapticFeedback.selectionClick();
              setState(() => _activeFilter = filter);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isActive ? _Palette.secondary : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isActive ? _Palette.secondary : _Palette.border,
                ),
                boxShadow: isActive
                    ? const [
                        BoxShadow(
                          color: Color(0x33006C49),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    filter,
                    style: TextStyle(
                      color: isActive ? Colors.white : _Palette.ink,
                      fontSize: 13,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? Colors.white.withAlpha(51)
                          : _Palette.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      filter == 'Delivered'
                          ? DeliveryFlowStore.instance.deliveredCount.toString()
                          : _count(parcels, filter).toString(),
                      style: TextStyle(
                        color: isActive ? Colors.white : _Palette.inkVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildList(List<RiderParcel> items) {
    // New assignments always sit on top, newest first. Everything already in
    // progress keeps the order the Station Hub sent.
    final newItems = sortNewDeliveries(
      items.where(
        (parcel) =>
            parcel.isNewAssignment && !_deferredNew.contains(_keyOf(parcel)),
      ),
    );
    final others = items.where((parcel) => !parcel.isNewAssignment).toList();

    final children = <Widget>[];
    if (newItems.isNotEmpty) {
      children.add(_NewSectionHeader(count: newItems.length));
      for (final parcel in newItems) {
        children.add(_buildCard(parcel));
      }
      if (others.isNotEmpty) children.add(const SizedBox(height: 4));
    }
    for (final parcel in others) {
      children.add(_buildCard(parcel));
    }
    if (children.isEmpty) children.add(_buildEmptyState());

    return RefreshIndicator(
      color: _Palette.secondary,
      onRefresh: () async {
        await _store.refreshParcels();
        if (mounted) setState(() {});
      },
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          110 + MediaQuery.of(context).padding.bottom,
        ),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, index) => children[index],
      ),
    );
  }

  Widget _buildCard(RiderParcel parcel) {
    final key = _keyOf(parcel);
    return _ParcelCard(
      parcel: parcel,
      onTap: () => _openDetails(parcel),
      isUnseen: _store.isUnseen(parcel),
      highlighted: _highlight.contains(key),
      busy: _busy.contains(key),
      onStart: () => _startOnTheWay(parcel),
      onDelivered: () => _markDelivered(parcel),
    );
  }

  Widget _buildEmptyState() {
    if (_store.isLoading && !_store.hasLoaded) {
      return Container(
        padding: const EdgeInsets.all(32),
        child: const Center(
          child: CircularProgressIndicator(color: _Palette.secondary),
        ),
      );
    }

    final hasError = _store.error != null;
    final noMatches = !hasError && _hasSearchOrOptions;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: _Palette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A143224),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: hasError ? _Palette.warnBg : _Palette.surfaceLow,
            child: Icon(
              hasError
                  ? Icons.cloud_off_rounded
                  : (noMatches
                        ? Icons.search_off_rounded
                        : Icons.inventory_2_outlined),
              color: hasError ? _Palette.warnInk : _Palette.secondary,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            hasError
                ? 'Station Hub unavailable'
                : (noMatches ? 'No matching parcels' : 'No new deliveries'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _Palette.ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _store.error ??
                (noMatches
                    ? 'Try a different search or clear your filters.'
                    : 'New assignments will appear here. Pull down to refresh.'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (noMatches) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: _clearSearchAndOptions,
              style: TextButton.styleFrom(
                foregroundColor: _Palette.secondary,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              child: const Text('Clear search and filters'),
            ),
          ],
          if (hasError) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: _store.isLoading ? null : _store.refresh,
              style: TextButton.styleFrom(
                foregroundColor: _Palette.secondary,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              child: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// One delivered parcel card (Delivered filter)
// ─────────────────────────────────────────────────────────────────────────────
class _DeliveredCard extends StatelessWidget {
  const _DeliveredCard({required this.parcel, required this.onTap});

  final DeliveredParcel parcel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final deliveredAt = parcel.deliveredAt;
    final cash = parcel.codCollected;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(_radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_radius),
            border: Border.all(color: _Palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      parcel.tracking,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _Palette.outline,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _Palette.mintStrong,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Delivered',
                      style: TextStyle(
                        color: _Palette.mintInk,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (parcel.product.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  parcel.product,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _Palette.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
              if (parcel.buyer.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  parcel.buyer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _Palette.inkVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.event_available_outlined,
                    size: 15,
                    color: _Palette.secondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      deliveredAt == null
                          ? 'Delivery time not recorded'
                          : 'Delivered ${phTimeLabel(deliveredAt)}',
                      style: const TextStyle(
                        color: _Palette.inkVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (cash != null)
                    Text(
                      'COD ${deliveredCash(cash)}',
                      style: const TextStyle(
                        color: _Palette.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// One assigned parcel card
// ─────────────────────────────────────────────────────────────────────────────
class _ParcelCard extends StatelessWidget {
  const _ParcelCard({
    required this.parcel,
    required this.onTap,
    required this.isUnseen,
    required this.highlighted,
    required this.busy,
    required this.onStart,
    required this.onDelivered,
  });

  final RiderParcel parcel;
  final VoidCallback onTap;
  final bool isUnseen;
  final bool highlighted;
  final bool busy;
  final VoidCallback onStart;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) {
    // Pickup-from-seller parcels use the redesigned layout.
    if (parcel.stage == RiderStage.readyForPickup) {
      return _PickupCard(
        parcel: parcel,
        onTap: onTap,
        isUnseen: isUnseen,
        highlighted: highlighted,
      );
    }

    final style = _StageStyle.of(parcel.stage);
    final onTheWay =
        parcel.stage == RiderStage.onTheWayToHub ||
        parcel.stage == RiderStage.onTheWayToBuyer;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 350),
      decoration: BoxDecoration(
        color: isUnseen ? const Color(0xFFE9F9F0) : Colors.white,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(
          color: highlighted
              ? _Palette.secondary
              : (isUnseen
                    ? const Color(0xFF9CE7BF)
                    : (onTheWay
                          ? _Palette.secondary.withAlpha(90)
                          : _Palette.border)),
          width: highlighted ? 1.6 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A143224),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(_radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: style.bg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(style.icon, color: style.fg, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  parcel.tracking,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _Palette.outline,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              if (isUnseen) ...[
                                const SizedBox(width: 6),
                                const _NewTag(),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            riderStageTitle(parcel),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onTheWay
                                  ? _Palette.secondary
                                  : _Palette.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                          if (parcel.product?.hasName == true) ...[
                            const SizedBox(height: 3),
                            Text(
                              parcel.product!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _Palette.inkVariant,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          _DeliveryTimeLine(parcel: parcel),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: style.bg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: style.fg.withAlpha(40)),
                      ),
                      child: Text(
                        riderStageBadge(parcel.stage),
                        style: TextStyle(
                          color: style.fg,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, thickness: 1, color: _Palette.surface),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      onTheWay
                          ? Icons.local_shipping_outlined
                          : Icons.location_on_outlined,
                      size: 20,
                      color: _Palette.secondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        riderStageSubtitle(parcel),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _Palette.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
                _ParcelActions(
                  parcel: parcel,
                  busy: busy,
                  onStart: onStart,
                  onDelivered: onDelivered,
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, thickness: 1, color: _Palette.surface),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        riderAssignmentLabel(parcel),
                        style: const TextStyle(
                          color: _Palette.inkVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Text(
                      'View details',
                      style: TextStyle(
                        color: _Palette.secondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: _Palette.secondary,
                      size: 20,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "On the way" beside "Delivered", following the existing status flow.
class _ParcelActions extends StatelessWidget {
  const _ParcelActions({
    required this.parcel,
    required this.busy,
    required this.onStart,
    required this.onDelivered,
  });

  final RiderParcel parcel;
  final bool busy;
  final VoidCallback onStart;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) {
    final stage = parcel.stage;
    final isDelivery = parcel.assignment == 'delivery';
    final scanType = riderScanTypeFor(parcel);
    final canStart = scanType != null && scanType != 'delivered';
    final onTheWay = stage == RiderStage.onTheWayToBuyer;
    final showDelivered =
        isDelivery && (stage == RiderStage.forDelivery || onTheWay);
    final showOnTheWay = canStart || onTheWay;

    if (!showOnTheWay && !showDelivered) return const SizedBox.shrink();

    final startEnabled = canStart && !busy;
    final deliveredEnabled = onTheWay && !busy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            if (showOnTheWay)
              Expanded(
                child: _DeliveryButton(
                  label: 'On the way',
                  enabled: startEnabled,
                  busy: busy,
                  onPressed: onStart,
                ),
              ),
            if (showOnTheWay && showDelivered) const SizedBox(width: 10),
            if (showDelivered)
              Expanded(
                child: _DeliveryButton(
                  label: 'Delivered',
                  enabled: deliveredEnabled,
                  busy: busy,
                  onPressed: onDelivered,
                ),
              ),
          ],
        ),
        if (showDelivered && stage == RiderStage.forDelivery) ...[
          const SizedBox(height: 6),
          const Text(
            'Start it first: tap On the way to begin the delivery.',
            style: TextStyle(
              color: _Palette.outline,
              fontSize: 11.5,
              height: 1.3,
            ),
          ),
        ],
      ],
    );
  }
}

class _DeliveryButton extends StatelessWidget {
  const _DeliveryButton({
    required this.label,
    required this.enabled,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: _Palette.secondary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _Palette.surface,
          disabledForegroundColor: _Palette.outline,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// The real time the parcel reached the rider, in Philippine time.
class _DeliveryTimeLine extends StatelessWidget {
  const _DeliveryTimeLine({required this.parcel});

  final RiderParcel parcel;

  @override
  Widget build(BuildContext context) {
    final sentAt = parcel.sentAt;
    final label = sentAt != null
        ? phAssignedLabel(sentAt)
        : (parcel.etaLabel.trim().isEmpty
              ? 'Assigned time unavailable'
              : parcel.etaLabel.trim());

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      runSpacing: 2,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _Palette.inkVariant,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (sentAt != null)
          Text(
            '· ${phTimeAgo(sentAt)}',
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
      ],
    );
  }
}

class _NewTag extends StatelessWidget {
  const _NewTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFD3F5E2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF55C48A)),
      ),
      child: const Text(
        'New',
        style: TextStyle(
          color: Color(0xFF006C49),
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _NewSectionHeader extends StatelessWidget {
  const _NewSectionHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Row(
        children: [
          const Icon(
            Icons.fiber_new_rounded,
            color: _Palette.secondary,
            size: 20,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'New deliveries ($count)',
              style: const TextStyle(
                color: _Palette.ink,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            '$count ${count == 1 ? 'parcel' : 'parcels'} waiting',
            style: const TextStyle(
              color: _Palette.outline,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _NewArrivalsBanner extends StatelessWidget {
  const _NewArrivalsBanner({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _Palette.forestDeep,
      borderRadius: BorderRadius.circular(26),
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.arrow_upward_rounded,
                color: _Palette.mint,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$count new ${count == 1 ? 'delivery' : 'deliveries'}. Show ${count == 1 ? 'it' : 'them'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pickup from seller card (redesign: waybill, merchant, address, parcel chips)
// Same data and same onTap as the original card; only the look changed.
// ─────────────────────────────────────────────────────────────────────────────
class _PickupCard extends StatelessWidget {
  const _PickupCard({
    required this.parcel,
    required this.onTap,
    required this.isUnseen,
    required this.highlighted,
  });

  final RiderParcel parcel;
  final VoidCallback onTap;
  final bool isUnseen;
  final bool highlighted;

  static String _text(Object? value) => '${value ?? ''}'.trim();

  @override
  Widget build(BuildContext context) {
    final seller = _text(parcel.seller);
    final address = _text(parcel.sellerAddress);
    final items = _text(parcel.items);
    final productName = _text(parcel.product?.name);
    final moreItems = parcel.product?.moreLabel;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 350),
      decoration: BoxDecoration(
        color: isUnseen ? const Color(0xFFE9F9F0) : Colors.white,
        borderRadius: BorderRadius.circular(_radius + 4),
        border: Border.all(
          color: highlighted
              ? _Palette.secondary
              : (isUnseen ? const Color(0xFF9CE7BF) : _Palette.border),
          width: highlighted ? 1.6 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D143224),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(_radius + 4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Waybill reference + live status pill.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WAYBILL REFERENCE',
                            style: TextStyle(
                              color: _Palette.outline,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  parcel.tracking,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _Palette.ink,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (isUnseen) ...[
                                const SizedBox(width: 6),
                                const _NewTag(),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          _DeliveryTimeLine(parcel: parcel),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _Palette.surfaceLow,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _Palette.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF2ECC71),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            riderStageBadge(parcel.stage),
                            style: const TextStyle(
                              color: _Palette.mintInk,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, thickness: 1, color: _Palette.border),
                const SizedBox(height: 12),

                // Merchant identity.
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _Palette.surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _Palette.border),
                      ),
                      child: const Icon(
                        Icons.storefront_outlined,
                        color: _Palette.secondary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            seller.isEmpty ? riderStageTitle(parcel) : seller,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _Palette.ink,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Pickup from seller (Merchant)',
                            style: TextStyle(
                              color: _Palette.outline,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Pickup address.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: _Palette.surface,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.pin_drop_outlined,
                        color: _Palette.secondary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PICKUP ADDRESS',
                            style: TextStyle(
                              color: _Palette.secondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            address.isEmpty
                                ? riderStageSubtitle(parcel)
                                : address,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _Palette.ink,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Parcel + payment chips.
                if (items.isNotEmpty || parcel.isCod) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _Palette.surfaceLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _Palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (items.isNotEmpty)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                size: 18,
                                color: _Palette.secondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      productName.isNotEmpty
                                          ? productName
                                          : items,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _Palette.ink,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        height: 1.3,
                                      ),
                                    ),
                                    if (moreItems != null) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        moreItems,
                                        style: const TextStyle(
                                          color: _Palette.secondary,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        if (items.isNotEmpty && parcel.isCod)
                          const SizedBox(height: 8),
                        if (parcel.isCod)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: _Palette.border),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.payments_outlined,
                                  size: 16,
                                  color: _Palette.secondary,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Cash on Delivery (COD)',
                                  style: TextStyle(
                                    color: _Palette.ink,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // CTA styled like the redesign's "Navigate to Seller" button.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: _Palette.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.near_me_outlined,
                        size: 18,
                        color: _Palette.secondary,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'View pickup details',
                        style: TextStyle(
                          color: _Palette.secondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StageStyle {
  const _StageStyle(this.fg, this.bg, this.icon);

  final Color fg, bg;
  final IconData icon;

  static _StageStyle of(RiderStage stage) => switch (stage) {
    RiderStage.readyForPickup => const _StageStyle(
      _Palette.warnInk,
      _Palette.warnBg,
      Icons.shopping_bag_outlined,
    ),
    RiderStage.onTheWayToHub => const _StageStyle(
      _Palette.mintInk,
      _Palette.surfaceLow,
      Icons.local_shipping_rounded,
    ),
    RiderStage.forDelivery => const _StageStyle(
      _Palette.blue,
      _Palette.blueSoft,
      Icons.inventory_2_outlined,
    ),
    RiderStage.onTheWayToBuyer => const _StageStyle(
      _Palette.mintInk,
      _Palette.surfaceLow,
      Icons.near_me_rounded,
    ),
    RiderStage.linehaul => const _StageStyle(
      _Palette.forestDeep,
      _Palette.mintStrong,
      Icons.local_shipping_outlined,
    ),
    RiderStage.deliveryFailed => const _StageStyle(
      _Palette.error,
      _Palette.errorContainer,
      Icons.timer_off_outlined,
    ),
    RiderStage.delivered => const _StageStyle(
      _Palette.mintInk,
      _Palette.surfaceLow,
      Icons.check_circle_outline,
    ),
  };
}

/// Bottom sheet behind the tune button: sort order + cash-on-delivery filter.
class _OptionsSheet extends StatefulWidget {
  const _OptionsSheet({required this.initial});

  final _ParcelOptions initial;

  @override
  State<_OptionsSheet> createState() => _OptionsSheetState();
}

class _OptionsSheetState extends State<_OptionsSheet> {
  late _SortMode _sort = widget.initial.sort;
  late bool _codOnly = widget.initial.codOnly;

  static const _sortLabels = {
    _SortMode.newest: 'Hub order (default)',
    _SortMode.tracking: 'Tracking number',
    _SortMode.seller: 'Seller name (A–Z)',
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _Palette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Sort & filter',
                    style: TextStyle(
                      color: _Palette.forestDeep,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _sort = _SortMode.newest;
                    _codOnly = false;
                  }),
                  style: TextButton.styleFrom(
                    foregroundColor: _Palette.secondary,
                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'SORT BY',
              style: TextStyle(
                color: _Palette.outline,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4),
            for (final mode in _SortMode.values)
              _OptionRow(
                label: _sortLabels[mode]!,
                selected: _sort == mode,
                icon: _sort == mode
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                onTap: () => setState(() => _sort = mode),
              ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: _Palette.surface),
            const SizedBox(height: 8),
            const Text(
              'SHOW ONLY',
              style: TextStyle(
                color: _Palette.outline,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4),
            _OptionRow(
              label: 'Cash on delivery parcels',
              selected: _codOnly,
              icon: _codOnly
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              onTap: () => setState(() => _codOnly = !_codOnly),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  _ParcelOptions(sort: _sort, codOnly: _codOnly),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _Palette.secondary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? _Palette.secondary : _Palette.outline,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: _Palette.ink,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.alpha});

  final double size;
  final int alpha;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withAlpha(alpha)),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withAlpha(0)]),
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({
    required this.value,
    required this.label,
    this.accent = false,
  });

  final String value, label;

  /// Highlights the value in mint (used for the first column).
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent ? _Palette.mint : Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _Palette.onForestMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryDivider extends StatelessWidget {
  const _SummaryDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 34, color: const Color(0x26FFFFFF));
  }
}
