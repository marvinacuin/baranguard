import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../reports/services/report_service.dart';

class DailyReportLimitCard extends StatefulWidget {
  const DailyReportLimitCard({
    this.reportService,
    @visibleForTesting this.now = DateTime.now,
    super.key,
  });

  final ReportService? reportService;
  final DateTime Function() now;

  @override
  State<DailyReportLimitCard> createState() => _DailyReportLimitCardState();
}

class _DailyReportLimitCardState extends State<DailyReportLimitCard>
    with WidgetsBindingObserver {
  late final ReportService _service;
  late Stream<int?> _quota;
  StreamSubscription<String?>? _account;
  String? _identity;
  int? _confirmed;
  bool _failed = false;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _service = widget.reportService ?? ReportService();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _account = _service.watchQuotaUser().listen((_) {
      if (mounted) setState(_refresh);
    });
  }

  void _refresh() {
    _midnight?.cancel();
    final now = widget.now();
    final identity =
        '${_service.quotaUserId}_${ReportService.nextDailyQuotaReset(now)}';
    if (_identity != identity || _failed) {
      _identity = identity;
      _confirmed = null;
      _failed = false;
      _quota = _service.watchDailyQuota();
    }
    _midnight = Timer(
      ReportService.nextDailyQuotaReset(now).difference(now) +
          const Duration(milliseconds: 1),
      () {
        if (mounted) setState(_refresh);
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(_refresh);
    } else {
      _midnight?.cancel();
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _account?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.surface,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: AppColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.standard),
      child: StreamBuilder<int?>(
        key: ValueKey(_identity),
        stream: _quota,
        builder: (context, snapshot) {
          final limit = ReportService.dailyReportLimit;
          if (snapshot.hasError) {
            if (!_failed) {
              debugPrint('Daily quota listener failed: ${snapshot.error}');
            }
            _failed = true;
          } else if (snapshot.connectionState != ConnectionState.waiting &&
              snapshot.data != null) {
            _confirmed = snapshot.data;
            _failed = false;
          }
          final used = _confirmed;
          final loading = !_failed && used == null;
          final available = !_failed && used != null;
          final remaining = used == null ? null : limit - used;
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      color: AppColors.secondary,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.small),
                    Expanded(
                      child: Text(
                        'Daily Report Limit',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryText,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (available) ...[
                      const SizedBox(width: AppSpacing.small),
                      Text(
                        '$remaining / $limit',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: remaining == 0
                              ? AppColors.error
                              : const Color(0xFF27844F),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.medium),
                if (available) ...[
                  Semantics(
                    key: const ValueKey('daily-quota-progress'),
                    label: 'Daily reports remaining: $remaining of $limit',
                    child: Row(
                      children: [
                        for (var index = 0; index < limit; index++) ...[
                          if (index > 0) const SizedBox(width: 6),
                          Expanded(
                            child: Container(
                              key: ValueKey('quota-segment-$index'),
                              height: 6,
                              decoration: BoxDecoration(
                                color: index < remaining!
                                    ? const Color(0xFF27844F)
                                    : AppColors.subtleSurface,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                ] else
                  Text(
                    loading
                        ? 'Loading daily quota…'
                        : 'Daily quota unavailable. Please try again later.',
                  ),
                if (!available) const SizedBox(height: AppSpacing.small),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: AppSpacing.medium,
                  runSpacing: AppSpacing.xSmall,
                  children: [
                    if (available)
                      Text(
                        remaining == 0
                            ? 'Daily Report Limit Reached · 0 reports remaining today'
                            : '$remaining ${remaining == 1 ? 'report' : 'reports'} remaining today',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: remaining == 0
                              ? AppColors.error
                              : const Color(0xFF27844F),
                        ),
                      ),
                    Text(
                      'Resets at 12:00 AM',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
