import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:baranguard/features/reports/presentation/screens/report_screen.dart';
import 'package:baranguard/features/notifications/screens/notification_screen.dart';
import 'package:baranguard/features/notifications/services/notification_service.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';
import 'package:baranguard/features/moderation/citizen_reporting_access.dart';
import 'package:baranguard/core/services/connectivity_service.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';
import '../widgets/daily_report_limit_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _minimumOpeningDuration = Duration(milliseconds: 350);

  String fullName = "Loading...";
  String email = "";

  int totalReports = 0;
  int pendingReports = 0;
  int inProgressReports = 0;
  int resolvedReports = 0;
  bool _isLoading = false;
  bool _isRetrying = false;
  bool _isOpeningReport = false;
  Object? _loadError;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  NetworkStatus _lastNetworkStatus = NetworkStatus.checking;

  @override
  void initState() {
    super.initState();
    _lastNetworkStatus = _connectivityService.status;
    _connectivityService.addListener(_handleNetworkChange);
    if (_connectivityService.status == NetworkStatus.online) {
      _loadHomeData();
    }
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_handleNetworkChange);
    super.dispose();
  }

  void _handleNetworkChange() {
    if (!mounted) return;
    final status = _connectivityService.status;
    final becameOnline =
        status == NetworkStatus.online &&
        _lastNetworkStatus != NetworkStatus.online;
    _lastNetworkStatus = status;
    setState(() {});

    if (becameOnline && !_isRetrying) {
      _loadHomeData();
    }
  }

  Future<void> _retryHome() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
    });

    try {
      final status = await _connectivityService.refresh();
      if (status == NetworkStatus.online) {
        await _loadHomeData();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRetrying = false;
        });
      }
    }
  }

  Future<void> _openReport() async {
    if (_isOpeningReport) return;
    final openingTimer = Stopwatch()..start();
    setState(() => _isOpeningReport = true);
    try {
      final remaining = _minimumOpeningDuration - openingTimer.elapsed;
      if (remaining > Duration.zero) {
        await Future<void>.delayed(remaining);
      }
      if (!mounted) return;
      setState(() => _isOpeningReport = false);
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ReportScreen()),
      );
    } finally {
      if (mounted && _isOpeningReport) {
        setState(() => _isOpeningReport = false);
      }
    }
  }

  Future<void> _loadHomeData() async {
    if (_isLoading || _connectivityService.status != NetworkStatus.online) {
      return;
    }

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      await Future.wait([loadUser(), loadDashboardStats()]);
      if (mounted) {
        setState(() {
          _loadError = null;
        });
      }
    } catch (e) {
      debugPrint("Citizen home loading error: $e");
      if (mounted) {
        setState(() {
          _loadError = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // =========================
  // LOAD USER
  // =========================

  Future<void> loadUser() async {
    final user = _auth.currentUser;

    if (user == null) throw Exception("No authenticated user.");

    final doc = await _firestore.collection("users").doc(user.uid).get();

    if (!doc.exists) throw Exception("Profile not found.");

    if (!mounted) return;

    setState(() {
      fullName = doc["fullName"];
      email = doc["email"];
    });
  }

  // =========================
  // LOAD DASHBOARD STATS
  // =========================

  Future<void> loadDashboardStats() async {
    final user = _auth.currentUser;

    if (user == null) throw Exception("No authenticated user.");

    final reportsSnapshot = await _firestore
        .collection("reports")
        .where("userId", isEqualTo: user.uid)
        .get();

    final reports = reportsSnapshot.docs
        .where((document) => isOperationalReport(document.data()))
        .toList();
    final total = reports.length;

    int pending = 0;
    int inProgress = 0;
    int resolved = 0;

    for (var doc in reports) {
      final data = doc.data();

      // =========================
      // PENDING
      // =========================

      if (data["status"] == "Pending") {
        pending++;
      }

      // =========================
      // IN PROGRESS
      // =========================

      if (data["status"] == "In Progress") {
        inProgress++;
      }

      // =========================
      // RESOLVED
      // =========================

      if (data["status"] == "Resolved") {
        resolved++;
      }
    }

    if (!mounted) return;

    setState(() {
      totalReports = total;
      pendingReports = pending;
      inProgressReports = inProgress;
      resolvedReports = resolved;
    });
  }

  // =========================
  // DASHBOARD CARD
  // =========================

  Widget dashboardCard(String title, String value, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            Text(
              value,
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

  Widget _buildReportAction(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.standard),
      decoration: BoxDecoration(
        color: AppColors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.large),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.medium),
                ),
                child: const Icon(
                  Icons.campaign_outlined,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.medium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Report an Issue",
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xSmall),
                    Text(
                      "Help keep Sto. Tomas safe and clean by reporting environmental and safety concerns.",
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.standard),
          SizedBox(
            width: double.infinity,
            child: ReportingAccessGate(
              onAllowed: _openReport,
              builder: (context, suspended, onTap) => ElevatedButton.icon(
                onPressed: _isOpeningReport ? null : onTap,
                icon: _isOpeningReport
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : Icon(suspended ? Icons.lock_clock_outlined : Icons.add),
                label: Text(
                  _isOpeningReport
                      ? "Opening..."
                      : suspended
                      ? "Reporting Temporarily Unavailable"
                      : "Submit a Report",
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final networkStatus = _connectivityService.status;

    if (networkStatus == NetworkStatus.checking) {
      return const Center(child: CircularProgressIndicator());
    }

    if (networkStatus == NetworkStatus.offline) {
      return Center(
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
                onPressed: _isRetrying ? null : _retryHome,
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
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 52, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                "Unable to load your dashboard.\nPlease check your internet connection and try again.",
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _isRetrying ? null : _retryHome,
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
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.standard,
          AppSpacing.large,
          AppSpacing.standard,
          AppSpacing.xLarge,
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            // =========================
            // HEADER
            // =========================
            Row(
              children: [
                // =========================
                // PROFILE ICON
                // =========================
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.primaryContainer,
                  child: const Icon(
                    Icons.person,
                    color: AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: AppSpacing.medium),

                // =========================
                // USER NAME
                // =========================
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        "Welcome 👋",

                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.secondaryText,
                        ),
                      ),

                      const SizedBox(height: AppSpacing.xSmall),

                      Text(
                        fullName,

                        maxLines: 1,

                        overflow: TextOverflow.ellipsis,

                        style: Theme.of(context).textTheme.displaySmall,
                      ),
                    ],
                  ),
                ),

                // =========================
                // NOTIFICATION BUTTON
                // =========================
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _notificationService.watchNotifications(),

                  builder: (context, snapshot) {
                    int unreadCount = 0;

                    if (snapshot.hasData) {
                      unreadCount = snapshot.data!.docs.where((doc) {
                        final data = doc.data();

                        return data["isRead"] != true &&
                            data['deletedByCitizen'] != true;
                      }).length;
                    }

                    return Stack(
                      clipBehavior: Clip.none,

                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: BorderRadius.circular(
                              AppRadii.medium,
                            ),
                          ),

                          child: IconButton(
                            tooltip: 'Notifications',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const NotificationScreen(),
                                ),
                              );
                            },

                            icon: const Icon(
                              Icons.notifications_outlined,
                              color: AppColors.primary,
                              size: 24,
                            ),
                          ),
                        ),

                        // =========================
                        // UNREAD BADGE
                        // =========================
                        if (unreadCount > 0)
                          Positioned(
                            right: -3,
                            top: -3,

                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 19,
                                minHeight: 19,
                              ),

                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),

                              decoration: const BoxDecoration(
                                color: AppColors.error,
                                shape: BoxShape.circle,
                              ),

                              child: Center(
                                child: Text(
                                  unreadCount > 99
                                      ? "99+"
                                      : unreadCount.toString(),

                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.large),

            // =========================
            // USER INFORMATION CARD
            // =========================
            Container(
              width: double.infinity,

              padding: const EdgeInsets.all(AppSpacing.standard),

              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppRadii.large),
              ),

              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: Colors.white,
                    size: 28,
                  ),

                  const SizedBox(width: AppSpacing.medium),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        const Text(
                          "Your Barangay",

                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),

                        const SizedBox(height: 4),

                        const Text(
                          "Sto. Tomas, Biñan, Laguna",

                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        if (email.isNotEmpty) ...[
                          const SizedBox(height: 4),

                          Text(
                            email,

                            maxLines: 1,

                            overflow: TextOverflow.ellipsis,

                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.large),

            _buildReportAction(context),

            const SizedBox(height: AppSpacing.large),

            const DailyReportLimitCard(),

            const SizedBox(height: AppSpacing.large),

            // =========================
            // DASHBOARD TITLE
            // =========================
            Text(
              "Report Overview",
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.medium),

            // =========================
            // STATISTICS
            // =========================
            LayoutBuilder(
              builder: (context, constraints) {
                final cards = [
                  dashboardCard(
                    "Total Reports",
                    totalReports.toString(),
                    Icons.description_outlined,
                    AppColors.secondary,
                  ),
                  dashboardCard(
                    "Pending",
                    pendingReports.toString(),
                    Icons.access_time_rounded,
                    AppColors.pending,
                  ),
                  dashboardCard(
                    "In Progress",
                    inProgressReports.toString(),
                    Icons.sync_rounded,
                    AppColors.inProgress,
                  ),
                  dashboardCard(
                    "Resolved",
                    resolvedReports.toString(),
                    Icons.check_circle_outline,
                    AppColors.resolved,
                  ),
                ];

                final columns = constraints.maxWidth >= 760
                    ? 4
                    : constraints.maxWidth < 300
                    ? 1
                    : 2;
                final cardWidth =
                    (constraints.maxWidth - AppSpacing.medium * (columns - 1)) /
                    columns;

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

            // =========================
            // FOOTER
            // =========================
            Center(
              child: Text(
                "BARANGUARD • Community Safety & Sanitation",

                textAlign: TextAlign.center,

                style: TextStyle(fontSize: 11, color: AppColors.secondaryText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
