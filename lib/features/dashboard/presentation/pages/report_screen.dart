import 'package:baranguard/features/reports/widgets/report_card_content.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:baranguard/features/map/presentation/screens/map_screen.dart';
import 'package:baranguard/core/services/connectivity_service.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_spacing.dart';
import 'package:baranguard/features/reports/widgets/resolution_proof_section.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';
import 'package:baranguard/features/reports/widgets/report_status_timeline.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final TextEditingController _searchController = TextEditingController();

  String selectedFilter = "All";
  int _reportStreamRevision = 0;
  bool _isRetryingReports = false;
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  NetworkStatus _lastNetworkStatus = NetworkStatus.checking;

  @override
  void initState() {
    super.initState();
    _lastNetworkStatus = _connectivityService.status;
    _connectivityService.addListener(_handleNetworkChange);
  }

  Future<void> _retryReports() async {
    if (_isRetryingReports) return;
    setState(() {
      _isRetryingReports = true;
    });

    try {
      final status = await _connectivityService.refresh();
      if (mounted && status == NetworkStatus.online) {
        setState(() {
          _reportStreamRevision++;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRetryingReports = false;
        });
      }
    }
  }

  void _handleNetworkChange() {
    if (!mounted) return;
    final status = _connectivityService.status;
    final becameOnline =
        status == NetworkStatus.online &&
        _lastNetworkStatus != NetworkStatus.online;
    _lastNetworkStatus = status;
    setState(() {
      if (becameOnline && !_isRetryingReports) {
        _reportStreamRevision++;
      }
    });
  }

  void _finishReportRetry() {
    if (!_isRetryingReports) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isRetryingReports) {
        setState(() {
          _isRetryingReports = false;
        });
      }
    });
  }

  Widget _reportsOfflineState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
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
              "Unable to load your reports. Please check your internet connection.",
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isRetryingReports ? null : _retryReports,
              icon: _isRetryingReports
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_isRetryingReports ? "Retrying..." : "Retry"),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_handleNetworkChange);
    _searchController.dispose();
    super.dispose();
  }

  Color statusColor(String status) {
    switch (status) {
      case "Resolved":
        return AppColors.resolved;

      case "In Progress":
        return AppColors.inProgress;

      default:
        return AppColors.pending;
    }
  }

  DateTime _reportActivityTime(Map<String, dynamic> data) {
    final value = data["updatedAt"] ?? data["createdAt"];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  void showReportDetails(BuildContext context, Map<String, dynamic> data) {
    final status = data["status"]?.toString() ?? "Pending";
    final (statusTitle, statusDescription) = switch (status) {
      "In Progress" => (
        "Action is being taken.",
        "The barangay is currently working on the reported issue.",
      ),
      "Resolved" => (
        "Your report has been resolved.",
        "The barangay has completed the necessary action for this report.",
      ),
      _ => (
        "Your report has been received.",
        "It is waiting for review by the barangay.",
      ),
    };

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(data["category"]?.toString() ?? "Unknown Issue"),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if ((data["imageUrl"]?.toString() ?? "").isNotEmpty) ...[
                    const Text(
                      "Incident Photo",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Semantics(
                          button: true,
                          label: 'Open incident photo full screen',
                          child: GestureDetector(
                            onTap: () => FullScreenReportImage.open(
                              context,
                              data["imageUrl"].toString(),
                            ),
                            child: Image.network(
                              data["imageUrl"].toString(),
                              fit: BoxFit.cover,
                              loadingBuilder:
                                  (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Container(
                                      color: Colors.grey.shade100,
                                      alignment: Alignment.center,
                                      child: const SizedBox(
                                        width: 28,
                                        height: 28,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                        ),
                                      ),
                                    );
                                  },
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  color: Colors.grey.shade200,
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                    size: 44,
                                    color: Colors.grey,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  const Text(
                    "Category",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(data["category"]?.toString() ?? "Unknown Issue"),
                  const SizedBox(height: 16),
                  const Text(
                    "Purok / Subdivision",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(data["purokSubdivision"]?.toString() ?? "Not specified"),
                  const SizedBox(height: 16),
                  const Text(
                    "Description",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(data["description"]?.toString() ?? "No description"),
                  const SizedBox(height: 16),
                  const Divider(color: AppColors.border),
                  const SizedBox(height: 12),
                  ReportStatusTimeline(reportData: data),
                  const SizedBox(height: AppSpacing.medium),
                  Text(
                    statusTitle,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xSmall),
                  Text(
                    statusDescription,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  ResolutionProofSection(reportData: data),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Close"),
            ),
          ],
        );
      },
    );
  }

  void viewReportOnMap(BuildContext context, Map<String, dynamic> data) {
    final latitude = (data["latitude"] as num?)?.toDouble();
    final longitude = (data["longitude"] as num?)?.toDouble();

    if (latitude == null || longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("This report has no location.")),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(latitude: latitude, longitude: longitude),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return SafeArea(
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Column(
              children: [
                // =========================
                // HEADER
                // =========================
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.standard,
                    AppSpacing.large,
                    AppSpacing.standard,
                    AppSpacing.medium,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          "My Reports",
                          style: Theme.of(context).textTheme.displaySmall,
                        ),
                      ),
                    ],
                  ),
                ),

                // =========================
                // SEARCH
                // =========================
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.standard,
                  ),
                  child: TextField(
                    controller: _searchController,

                    onChanged: (_) {
                      setState(() {});
                    },

                    decoration: InputDecoration(
                      hintText: "Search my reports...",

                      prefixIcon: const Icon(Icons.search),

                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();

                                setState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.medium),

                // =========================
                // FILTERS
                // =========================
                SizedBox(
                  height: 45,
                  child: ListView(
                    scrollDirection: Axis.horizontal,

                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.standard,
                    ),

                    children: ["All", "Pending", "In Progress", "Resolved"].map(
                      (filter) {
                        final selected = selectedFilter == filter;

                        return Padding(
                          padding: const EdgeInsets.only(
                            right: AppSpacing.small,
                          ),

                          child: ChoiceChip(
                            label: Text(filter),

                            selected: selected,

                            selectedColor: AppColors.primaryContainer,
                            backgroundColor: AppColors.surface,
                            side: BorderSide(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                            showCheckmark: true,
                            checkmarkColor: AppColors.primary,

                            labelStyle: TextStyle(
                              color: selected
                                  ? AppColors.primaryDark
                                  : AppColors.secondaryText,
                              fontWeight: FontWeight.w600,
                            ),

                            onSelected: (_) {
                              setState(() {
                                selectedFilter = filter;
                              });
                            },
                          ),
                        );
                      },
                    ).toList(),
                  ),
                ),

                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
        // =========================
        // REPORT LIST
        // =========================
        body: user == null
            ? const Center(child: Text("Please log in again."))
            : _connectivityService.status == NetworkStatus.checking
            ? const Center(child: CircularProgressIndicator())
            : _connectivityService.status == NetworkStatus.offline
            ? _reportsOfflineState()
            : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                key: ValueKey(_reportStreamRevision),
                stream: FirebaseFirestore.instance
                    .collection("reports")
                    .where("userId", isEqualTo: user.uid)
                    .snapshots(),

                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    debugPrint(
                      "Citizen reports stream error: ${snapshot.error}",
                    );
                    _finishReportRetry();
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.cloud_off_outlined,
                              size: 52,
                              color: Colors.grey,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              "Unable to load your reports.",
                              style: TextStyle(fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 5),
                            const Text(
                              "Please check your internet connection and try again.",
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _isRetryingReports
                                  ? null
                                  : _retryReports,
                              icon: _isRetryingReports
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh),
                              label: Text(
                                _isRetryingReports ? "Retrying..." : "Retry",
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const SizedBox();
                  }

                  _finishReportRetry();

                  final search = _searchController.text.trim().toLowerCase();

                  final reports = snapshot.data!.docs.where((document) {
                    final data = document.data();

                    if (!isOperationalReport(data)) return false;

                    final category = (data["category"] ?? "")
                        .toString()
                        .toLowerCase();

                    final description = (data["description"] ?? "")
                        .toString()
                        .toLowerCase();

                    final status = (data["status"] ?? "Pending").toString();

                    final matchesSearch =
                        search.isEmpty ||
                        category.contains(search) ||
                        description.contains(search);

                    final matchesFilter =
                        selectedFilter == "All" || status == selectedFilter;

                    return matchesSearch && matchesFilter;
                  }).toList();

                  reports.sort((a, b) {
                    final aTime = _reportActivityTime(a.data());
                    final bTime = _reportActivityTime(b.data());
                    return bTime.compareTo(aTime);
                  });

                  if (reports.isEmpty) {
                    return const Center(
                      child: Text("No matching reports found."),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.standard,
                      AppSpacing.small,
                      AppSpacing.standard,
                      AppSpacing.large,
                    ),

                    itemCount: reports.length,

                    itemBuilder: (context, index) {
                      final document = reports[index];

                      final data = document.data();

                      final category = data["category"] ?? "Unknown Issue";

                      final status = data["status"] ?? "Pending";

                      final description =
                          data["description"]?.toString() ?? "No description";

                      final purokSubdivision =
                          data["purokSubdivision"]?.toString() ??
                          "Not specified";

                      final color = statusColor(status.toString());

                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: Card(
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.medium,
                            ),

                            child: Padding(
                              padding: const EdgeInsets.all(
                                AppSpacing.standard,
                              ),

                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,

                                children: [
                                  ReportCardContent(
                                    category: category.toString(),
                                    status: status.toString(),
                                    description: description,
                                    location: purokSubdivision,
                                    color: color,
                                    data: data,
                                  ),
                                  const SizedBox(height: AppSpacing.medium),

                                  const Divider(),

                                  const SizedBox(height: AppSpacing.small),

                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final buttonWidth =
                                          (constraints.maxWidth - 8) / 2;

                                      return Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          SizedBox(
                                            width: buttonWidth,
                                            child: OutlinedButton.icon(
                                              onPressed: () =>
                                                  showReportDetails(
                                                    context,
                                                    data,
                                                  ),
                                              icon: const Icon(
                                                Icons.visibility_outlined,
                                                size: 17,
                                              ),
                                              label: const Text("Details"),
                                            ),
                                          ),
                                          SizedBox(
                                            width: buttonWidth,
                                            child: OutlinedButton.icon(
                                              onPressed: () => viewReportOnMap(
                                                context,
                                                data,
                                              ),
                                              icon: const Icon(
                                                Icons.map_outlined,
                                                size: 17,
                                              ),
                                              label: const Text("Map"),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
