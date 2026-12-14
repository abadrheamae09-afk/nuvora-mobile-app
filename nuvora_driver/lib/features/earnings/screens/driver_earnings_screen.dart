import 'package:flutter/material.dart';
import 'package:nuvora_driver/core/data/driver_store.dart';
import 'package:nuvora_driver/core/theme/nuvora_theme.dart';
import 'package:nuvora_driver/features/shared/widgets/driver_ui.dart';

class DriverEarningsScreen extends StatefulWidget {
  const DriverEarningsScreen({super.key});

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  @override
  void initState() {
    super.initState();
    DriverStore.instance.refreshEarnings();
  }

  @override
  Widget build(BuildContext context) {
    final store = DriverStore.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final earnings = store.earnings;
        final summary = store.earningsSummary;

        return RefreshIndicator(
          color: VColors.brique,
          onRefresh: store.refreshEarnings,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              const DriverHeader(
                eyebrow: 'Completed trips',
                title: 'Earnings',
                subtitle:
                    'Pay for the transport trips Nuvora has completed for you.',
              ),
              Padding(
                padding: vPageInsets,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Total earnings',
                                style: TextStyle(
                                  color: VColors.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              if (store.earningsLoading)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: VColors.brique,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            formatPeso(summary.total),
                            style: const TextStyle(
                              color: VColors.prune,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${summary.trips} completed '
                            '${summary.trips == 1 ? 'trip' : 'trips'} · '
                            '${summary.parcels} '
                            '${summary.parcels == 1 ? 'parcel' : 'parcels'}',
                            style: const TextStyle(
                              color: VColors.muted,
                              fontSize: 11.5,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          Text(
                            summary.rate > 0
                                ? 'Paid at ${formatPeso(summary.rate)} per parcel, '
                                      'the rate your logistics company set.'
                                : 'Your logistics company has not set a '
                                      'per-parcel rate yet, so completed trips '
                                      'show a zero amount.',
                            style: const TextStyle(
                              color: VColors.muted,
                              fontSize: 11.5,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (store.earningsError != null) ...[
                      const SizedBox(height: 14),
                      NoticeCard(
                        tone: NoticeTone.error,
                        icon: Icons.cloud_off_rounded,
                        title: 'Earnings not refreshed',
                        message: store.earningsError!,
                        action: TextButton(
                          onPressed: store.earningsLoading
                              ? null
                              : store.refreshEarnings,
                          child: const Text('Retry'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const SectionTitle('Completed trips'),
                    const SizedBox(height: 10),
                    if (earnings.isEmpty)
                      EmptyState(
                        icon: Icons.payments_outlined,
                        title: store.earningsLoading
                            ? 'Loading earnings'
                            : 'No completed trips yet',
                        message: store.earningsLoading
                            ? 'Fetching the trips your hub completed.'
                            : 'When a trip is completed, its per-parcel pay '
                                  'appears here.',
                      )
                    else
                      VCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < earnings.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                              _EarningRow(earning: earnings[i]),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    const NoticeCard(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'Paid by your logistics company',
                      message:
                          'Nuvora records the completed trips and the rate '
                          'your company set. The actual payout is released by '
                          'the logistics company outside this app.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EarningRow extends StatelessWidget {
  const _EarningRow({required this.earning});

  final DriverEarning earning;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: VColors.raisinSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              color: VColors.raisin,
              size: 18,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  earning.trip,
                  style: const TextStyle(
                    color: VColors.ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${earning.date.isEmpty ? 'Completed' : earning.date} · '
                  '${earning.parcels} '
                  '${earning.parcels == 1 ? 'parcel' : 'parcels'} × '
                  '${formatPeso(earning.rate)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: VColors.muted,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatPeso(earning.amount),
            style: const TextStyle(
              color: VColors.prune,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
