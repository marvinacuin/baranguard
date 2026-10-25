import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../reports/utils/report_visibility.dart';
import '../../../reports/widgets/report_category_section.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  late final Stream<QuerySnapshot<Map<String, dynamic>>>
  _statisticsReportsStream;
  Timer? _dayBoundaryTimer;
  NetworkStatus _networkStatus = NetworkStatus.checking;
  bool _isRetrying = false;

  @override
  void initState() {
    super.initState();
    _statisticsReportsStream = _firestore.collection("reports").snapshots();
    _scheduleDayBoundaryRefresh();
    _networkStatus = _connectivityService.status;
    _connectivityService.addListener(_onNetworkChanged);
  }

  @override
  void dispose() {
    _dayBoundaryTimer?.cancel();
    _connectivityService.removeListener(_onNetworkChanged);
    super.dispose();
  }

  void _scheduleDayBoundaryRefresh() {
    _dayBoundaryTimer?.cancel();
    final now = DateTime.now();
    final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);
    _dayBoundaryTimer = Timer(startOfTomorrow.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleDayBoundaryRefresh();
    });
  }

  void _onNetworkChanged() {
    if (!mounted) return;
    final status = _connectivityService.status;
    if (_networkStatus == NetworkStatus.offline &&
        !_isRetrying &&
        status != NetworkStatus.offline) {
      return;
    }
    setState(() => _networkStatus = status);
  }

  Future<void> _retry() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _networkStatus = NetworkStatus.checking;
    });
    final status = await _connectivityService.refresh();
    if (!mounted) return;
    setState(() {
      _networkStatus = status;
      _isRetrying = false;
    });
  }

  Widget _offlineState() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off, size: 52, color: Colors.grey),
          const SizedBox(height: 12),
          const Text(
            "You're offline",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          const Text(
            "Please check your internet connection and try again.",
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _isRetrying ? null : _retry,
            icon: _isRetrying
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.refresh),
            label: Text(_isRetrying ? "Retrying..." : "Retry"),
          ),
        ],
      ),
    ),
  );

  Widget _summaryCard({
    required String title,
    required IconData icon,
    required Color color,
    required int? count,
    bool hasError = false,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadii.medium),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: AppSpacing.medium),
            if (hasError)
              const Text("Unable to load count.", textAlign: TextAlign.center)
            else if (count == null)
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            else
              Text(
                count.toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.displaySmall,
              ),
            const SizedBox(height: AppSpacing.xSmall),
            Text(
              title,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.secondaryText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _DashboardStatistics _calculateStatistics(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final categoryCounts = <String, int>{
      for (final category in ReportCategorySection.options) category: 0,
    };
    var pendingCount = 0;
    var inProgressCount = 0;
    var resolvedCount = 0;
    var reportsTodayCount = 0;
    var unrecognizedCategoryCount = 0;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);

    for (final document in snapshot.docs) {
      final data = document.data();
      if (!isOperationalReport(data)) continue;

      final status = data["status"]?.toString();
      if (status == "Pending") {
        pendingCount++;
      } else if (status == "In Progress") {
        inProgressCount++;
      } else if (status == "Resolved") {
        resolvedCount++;
      } else {
        continue;
      }

      final createdAt = data["createdAt"];
      if (createdAt is Timestamp) {
        final createdDate = createdAt.toDate().toLocal();
        if (!createdDate.isBefore(startOfToday) &&
            createdDate.isBefore(startOfTomorrow)) {
          reportsTodayCount++;
        }
      }

      final categoryValue = data["category"];
      if (categoryValue is String &&
          categoryCounts.containsKey(categoryValue)) {
        categoryCounts[categoryValue] = categoryCounts[categoryValue]! + 1;
      } else {
        unrecognizedCategoryCount++;
      }
    }

    return _DashboardStatistics(
      pendingCount: pendingCount,
      inProgressCount: inProgressCount,
      resolvedCount: resolvedCount,
      reportsTodayCount: reportsTodayCount,
      categoryCounts: categoryCounts,
      unrecognizedCategoryCount: unrecognizedCategoryCount,
    );
  }

  Widget _statisticsSection(
    BuildContext context, {
    required _DashboardStatistics? statistics,
    required bool hasError,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "REPORT STATISTICS",
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.small),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: SizedBox(
              width: double.infinity,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.standard),
                  child: hasError
                      ? const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.large,
                          ),
                          child: Center(
                            child: Text(
                              "Unable to load report statistics.",
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : statistics == null
                      ? const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.large,
                          ),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : _StatisticsContent(statistics: statistics),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // =========================
  // RECENT REPORTS
  // =========================

  Widget recentReports() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection("reports")
          .orderBy("createdAt", descending: true)
          .limit(3)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text("Unable to load recent reports."));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final reports = snapshot.data!.docs.where((document) {
          final data = document.data() as Map<String, dynamic>;
          return isOperationalReport(data);
        }).toList();

        if (reports.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.standard),
              child: Center(child: Text("No reports yet.")),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.standard),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Recent Reports",
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.medium),
                ...reports.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;

                  final category = data["category"] ?? "Unknown Issue";

                  final status = data["status"] ?? "Unknown";

                  final isResolved = status == "Resolved";
                  final statusColor = isResolved
                      ? AppColors.resolved
                      : status == "In Progress"
                      ? AppColors.inProgress
                      : AppColors.pending;

                  return Container(
                    margin: const EdgeInsets.only(bottom: AppSpacing.small),
                    padding: const EdgeInsets.all(AppSpacing.medium),
                    decoration: BoxDecoration(
                      color: AppColors.subtleSurface,
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              AppRadii.medium,
                            ),
                          ),
                          child: Icon(
                            isResolved
                                ? Icons.check_circle_outline
                                : Icons.pending_actions,
                            color: statusColor,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.medium),

                        Expanded(
                          child: Text(
                            category.toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Text(
                            status.toString(),
                            style: TextStyle(
                              color: AppColors.statusText(statusColor),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("BARANGUARD ADMIN")),

      body: _networkStatus == NetworkStatus.checking
          ? const Center(child: CircularProgressIndicator())
          : _networkStatus == NetworkStatus.offline
          ? _offlineState()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.standard),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Dashboard",
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                  const SizedBox(height: AppSpacing.xSmall),

                  Text(
                    "Overview of barangay reports and citizens",
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.large),

                  StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _statisticsReportsStream,
                    builder: (context, snapshot) {
                      final statistics = snapshot.hasData
                          ? _calculateStatistics(snapshot.data!)
                          : null;
                      final hasError = snapshot.hasError;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final columnCount = constraints.maxWidth >= 760
                                  ? 4
                                  : constraints.maxWidth < 300
                                  ? 1
                                  : 2;
                              final cardWidth =
                                  (constraints.maxWidth -
                                      AppSpacing.medium * (columnCount - 1)) /
                                  columnCount;

                              final cards = <Widget>[
                                _summaryCard(
                                  title: "Pending Reports",
                                  icon: Icons.pending_actions,
                                  color: AppColors.pending,
                                  count: statistics?.pendingCount,
                                  hasError: hasError,
                                ),
                                _summaryCard(
                                  title: "In Progress",
                                  icon: Icons.sync,
                                  color: AppColors.inProgress,
                                  count: statistics?.inProgressCount,
                                  hasError: hasError,
                                ),
                                _summaryCard(
                                  title: "Resolved Reports",
                                  icon: Icons.check_circle_outline,
                                  color: AppColors.resolved,
                                  count: statistics?.resolvedCount,
                                  hasError: hasError,
                                ),
                                _summaryCard(
                                  title: "Reports Today",
                                  icon: Icons.today_outlined,
                                  color: AppColors.secondary,
                                  count: statistics?.reportsTodayCount,
                                  hasError: hasError,
                                ),
                              ];

                              return Wrap(
                                spacing: AppSpacing.medium,
                                runSpacing: AppSpacing.medium,
                                children: [
                                  for (final card in cards)
                                    SizedBox(width: cardWidth, child: card),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.large),
                          _statisticsSection(
                            context,
                            statistics: statistics,
                            hasError: hasError,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.large),

                  // =========================
                  // RECENT REPORTS
                  // =========================
                  recentReports(),

                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}

class _DashboardStatistics {
  const _DashboardStatistics({
    required this.pendingCount,
    required this.inProgressCount,
    required this.resolvedCount,
    required this.reportsTodayCount,
    required this.categoryCounts,
    required this.unrecognizedCategoryCount,
  });

  final int pendingCount;
  final int inProgressCount;
  final int resolvedCount;
  final int reportsTodayCount;
  final Map<String, int> categoryCounts;
  final int unrecognizedCategoryCount;

  int get highestCategoryCount => categoryCounts.values.fold<int>(
    0,
    (highest, categoryCount) => math.max(highest, categoryCount),
  );

  List<String> get mostReportedCategories {
    final highest = highestCategoryCount;
    if (highest == 0) return const [];
    return ReportCategorySection.options
        .where((category) => categoryCounts[category] == highest)
        .toList(growable: false);
  }
}

class _StatisticsContent extends StatelessWidget {
  const _StatisticsContent({required this.statistics});

  final _DashboardStatistics statistics;

  @override
  Widget build(BuildContext context) {
    final highestCount = statistics.highestCategoryCount;
    final leaders = statistics.mostReportedCategories;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Reports by Category",
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (highestCount == 0) ...[
          const SizedBox(height: AppSpacing.xSmall),
          const Text(
            "No report data yet.",
            style: TextStyle(color: AppColors.secondaryText),
          ),
        ],
        const SizedBox(height: AppSpacing.medium),
        for (final category in ReportCategorySection.options) ...[
          _CategoryBarRow(
            category: category,
            count: statistics.categoryCounts[category] ?? 0,
            highestCount: highestCount,
          ),
          if (category != ReportCategorySection.options.last)
            const SizedBox(height: AppSpacing.medium),
        ],
        if (statistics.unrecognizedCategoryCount > 0) ...[
          const SizedBox(height: AppSpacing.medium),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.medium),
            decoration: BoxDecoration(
              color: AppColors.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadii.medium),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    "Legacy / Unrecognized",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: AppSpacing.small),
                Text(
                  "${statistics.unrecognizedCategoryCount} reports",
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.large),
        const Divider(color: AppColors.border),
        const SizedBox(height: AppSpacing.medium),
        const Text(
          "MOST REPORTED ISSUE",
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.small),
        if (leaders.isEmpty) ...[
          Text("No reports yet", style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xSmall),
          const Text(
            "0 reports",
            style: TextStyle(color: AppColors.secondaryText),
          ),
        ] else if (leaders.length == 1) ...[
          Text(leaders.single, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xSmall),
          Text(
            "$highestCount ${highestCount == 1 ? "report" : "reports"}",
            style: const TextStyle(color: AppColors.secondaryText),
          ),
        ] else ...[
          Text(
            "Multiple categories tied",
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.small),
          for (final category in leaders)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xSmall),
              child: Text(category),
            ),
          const SizedBox(height: AppSpacing.xSmall),
          Text(
            "$highestCount ${highestCount == 1 ? "report" : "reports"} each",
            style: const TextStyle(color: AppColors.secondaryText),
          ),
        ],
      ],
    );
  }
}

class _CategoryBarRow extends StatelessWidget {
  const _CategoryBarRow({
    required this.category,
    required this.count,
    required this.highestCount,
  });

  final String category;
  final int count;
  final int highestCount;

  @override
  Widget build(BuildContext context) {
    final relativeWidth = highestCount == 0 ? 0.0 : count / highestCount;

    return Semantics(
      label: "$category, $count ${count == 1 ? "report" : "reports"}",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  category,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: AppSpacing.medium),
              Text(
                count.toString(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.small),
          LayoutBuilder(
            builder: (context, constraints) {
              final fillWidth = count == 0
                  ? 0.0
                  : math.min(
                      constraints.maxWidth,
                      math.max(4.0, constraints.maxWidth * relativeWidth),
                    );
              return ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: Container(
                  width: double.infinity,
                  height: 10,
                  color: AppColors.subtleSurface,
                  alignment: Alignment.centerLeft,
                  child: fillWidth == 0
                      ? null
                      : Container(width: fillWidth, color: AppColors.primary),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
