import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';

class AdminRemovedReportsScreen extends StatelessWidget {
  const AdminRemovedReportsScreen({super.key});

  DateTime _removedTime(Map<String, dynamic> data) {
    final value = data["removedAt"];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatRemovedAt(Object? value) {
    final dateTime = switch (value) {
      Timestamp timestamp => timestamp.toDate().toLocal(),
      DateTime dateTime => dateTime.toLocal(),
      _ => null,
    };
    if (dateTime == null) return "Time unavailable";

    const months = <String>[
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ];
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, "0");
    final period = dateTime.hour < 12 ? "AM" : "PM";
    return "${months[dateTime.month - 1]} ${dateTime.day}, "
        "${dateTime.year} • $hour:$minute $period";
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && context.mounted) {
          Navigator.of(context).pop(result);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text("Removed Reports")),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection("reports").snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.large),
                  child: Text(
                    "Unable to load removed reports. Please try again.",
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final reports =
                (snapshot.data?.docs ?? [])
                    .where((document) => isReportRemoved(document.data()))
                    .toList()
                  ..sort(
                    (a, b) => _removedTime(
                      b.data(),
                    ).compareTo(_removedTime(a.data())),
                  );

            if (reports.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.large),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 52,
                        color: AppColors.secondaryText,
                      ),
                      SizedBox(height: AppSpacing.medium),
                      Text(
                        "No removed reports",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(AppSpacing.standard),
              itemCount: reports.length,
              itemBuilder: (context, index) {
                final data = reports[index].data();

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Card(
                      margin: const EdgeInsets.only(bottom: AppSpacing.medium),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => _AdminRemovedReportDetailsScreen(
                                reportData: data,
                                removedAtText: _formatRemovedAt(
                                  data["removedAt"],
                                ),
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.standard),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(AppSpacing.small),
                                decoration: BoxDecoration(
                                  color: Colors.red.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.medium,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.remove_circle_outline,
                                  color: Colors.red,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.medium),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      data["category"]?.toString() ??
                                          "Unknown Issue",
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: AppSpacing.xSmall),
                                    Text(
                                      data["purokSubdivision"]?.toString() ??
                                          "Not specified",
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: AppColors.secondaryText,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.small),
                                    Text(
                                      "Reason: ${data["removedReason"]?.toString() ?? "Not specified"}",
                                    ),
                                    const SizedBox(height: AppSpacing.xSmall),
                                    Text(
                                      "Removed ${_formatRemovedAt(data["removedAt"])}",
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: AppColors.secondaryText,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.small),
                              const Padding(
                                padding: EdgeInsets.only(top: AppSpacing.small),
                                child: Icon(
                                  Icons.chevron_right,
                                  color: AppColors.secondaryText,
                                ),
                              ),
                            ],
                          ),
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

class _AdminRemovedReportDetailsScreen extends StatelessWidget {
  const _AdminRemovedReportDetailsScreen({
    required this.reportData,
    required this.removedAtText,
  });

  final Map<String, dynamic> reportData;
  final String removedAtText;

  Widget _imageUnavailablePlaceholder() {
    return Container(
      color: AppColors.subtleSurface,
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 40,
            color: AppColors.secondaryText,
          ),
          SizedBox(height: AppSpacing.small),
          Text(
            "Image unavailable",
            style: TextStyle(color: AppColors.secondaryText),
          ),
        ],
      ),
    );
  }

  Widget _detailField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpacing.xSmall),
        Text(value),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = reportData["imageUrl"]?.toString().trim() ?? "";
    final explanation =
        reportData["removedExplanation"]?.toString().trim() ?? "";

    return Scaffold(
      appBar: AppBar(title: const Text("Removed Report Details")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.standard),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Incident Photo",
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.small),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: imageUrl.isEmpty
                            ? _imageUnavailablePlaceholder()
                            : Semantics(
                                button: true,
                                label: 'Open incident photo full screen',
                                child: GestureDetector(
                                  onTap: () => FullScreenReportImage.open(
                                    context,
                                    imageUrl,
                                  ),
                                  child: Image.network(
                                    imageUrl,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                    loadingBuilder:
                                        (context, child, loadingProgress) {
                                          if (loadingProgress == null) {
                                            return child;
                                          }
                                          return Container(
                                            color: AppColors.subtleSurface,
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
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            _imageUnavailablePlaceholder(),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.standard),
                    const Divider(color: AppColors.border),
                    const SizedBox(height: AppSpacing.standard),
                    Text(
                      "Incident Information",
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    _detailField(
                      "Category",
                      reportData["category"]?.toString() ?? "Unknown Issue",
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    _detailField(
                      "Purok / Subdivision",
                      reportData["purokSubdivision"]?.toString() ??
                          "Not specified",
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    _detailField(
                      "Description",
                      reportData["description"]?.toString() ?? "No description",
                    ),
                    const SizedBox(height: AppSpacing.standard),
                    const Divider(color: AppColors.border),
                    const SizedBox(height: AppSpacing.standard),
                    Text(
                      "Original Report Status",
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.small),
                    Chip(
                      label: Text(
                        reportData["status"]?.toString() ?? "Pending",
                      ),
                    ),
                    const SizedBox(height: AppSpacing.standard),
                    const Divider(color: AppColors.border),
                    const SizedBox(height: AppSpacing.standard),
                    Text(
                      "Removal Information",
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    _detailField(
                      "Removal Reason",
                      reportData["removedReason"]?.toString() ??
                          "Not specified",
                    ),
                    if (explanation.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.medium),
                      _detailField("Removal Explanation", explanation),
                    ],
                    const SizedBox(height: AppSpacing.medium),
                    _detailField("Removed At", removedAtText),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
