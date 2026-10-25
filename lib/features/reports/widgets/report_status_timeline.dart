import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';

class ReportStatusTimeline extends StatelessWidget {
  final Map<String, dynamic> reportData;

  const ReportStatusTimeline({super.key, required this.reportData});

  DateTime? _dateTimeFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  String _formatTimestamp(DateTime? value) {
    if (value == null) return "Time unavailable";

    final localValue = value.toLocal();
    const monthNames = <String>[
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
    final date =
        "${monthNames[localValue.month - 1]} ${localValue.day}, ${localValue.year}";
    final hour = localValue.hour % 12 == 0 ? 12 : localValue.hour % 12;
    final minute = localValue.minute.toString().padLeft(2, "0");
    final period = localValue.hour < 12 ? "AM" : "PM";
    final time = "$hour:$minute $period";
    return "$date • $time";
  }

  @override
  Widget build(BuildContext context) {
    final status = reportData["status"]?.toString() ?? "Pending";
    final createdAt = _dateTimeFrom(reportData["createdAt"]);

    final inProgressAt = _dateTimeFrom(reportData["inProgressAt"]);
    final legacyInProgressAt = status == "In Progress"
        ? _dateTimeFrom(reportData["updatedAt"])
        : null;

    final entries = <_StatusTimelineEntry>[
      _StatusTimelineEntry(
        label: "Submitted",
        timestamp: createdAt,
        color: AppColors.pending,
      ),
      if (status == "In Progress" || status == "Resolved")
        _StatusTimelineEntry(
          label: "In Progress",
          timestamp: inProgressAt ?? legacyInProgressAt,
          color: AppColors.inProgress,
        ),
      if (status == "Resolved")
        _StatusTimelineEntry(
          label: "Resolved",
          timestamp: _dateTimeFrom(reportData["resolvedAt"]),
          color: AppColors.resolved,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          "Status History",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: AppSpacing.small),
        for (var index = 0; index < entries.length; index++)
          _TimelineRow(
            entry: entries[index],
            timestampText: _formatTimestamp(entries[index].timestamp),
            showConnector: index < entries.length - 1,
          ),
      ],
    );
  }
}

class _StatusTimelineEntry {
  final String label;
  final DateTime? timestamp;
  final Color color;

  const _StatusTimelineEntry({
    required this.label,
    required this.timestamp,
    required this.color,
  });
}

class _TimelineRow extends StatelessWidget {
  final _StatusTimelineEntry entry;
  final String timestampText;
  final bool showConnector;

  const _TimelineRow({
    required this.entry,
    required this.timestampText,
    required this.showConnector,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Icon(Icons.check_circle, size: 21, color: entry.color),
                if (showConnector)
                  Expanded(child: Container(width: 2, color: AppColors.border)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.small),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: showConnector ? AppSpacing.medium : 0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.xSmall),
                  Text(
                    timestampText,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
