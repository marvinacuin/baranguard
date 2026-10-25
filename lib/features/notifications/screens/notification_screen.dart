import 'package:flutter/material.dart';
import 'package:baranguard/features/notifications/widgets/notification_inbox.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:baranguard/features/notifications/services/notification_service.dart';
import 'package:baranguard/features/notifications/notification_model.dart';
import 'package:baranguard/core/utils/app_error_message.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';
import 'package:baranguard/features/reports/widgets/resolution_proof_section.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  final NotificationService _notificationService = NotificationService();
  final Set<String> _markingAsRead = {};
  final Set<String> _openingReportIds = {};
  late Stream<QuerySnapshot<Map<String, dynamic>>> _notificationsStream;

  @override
  void initState() {
    super.initState();
    _notificationsStream = _notificationService.watchNotifications();
  }

  int _streamRevision = 0;
  bool _isRetrying = false;

  void _retryNotifications() {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _streamRevision++;
      _notificationsStream = _notificationService.watchNotifications();
    });
  }

  void _finishRetry() {
    if (!_isRetrying) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isRetrying) {
        setState(() => _isRetrying = false);
      }
    });
  }

  Future<void> _markAsRead(String notificationId) async {
    if (_markingAsRead.contains(notificationId)) return;

    setState(() {
      _markingAsRead.add(notificationId);
    });

    try {
      await _notificationService.markAsRead(notificationId);
    } catch (e) {
      debugPrint("Mark notification as read error: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            appErrorMessage(
              e,
              fallback: "Unable to mark this notification as read.",
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _markingAsRead.remove(notificationId);
        });
      }
    }
  }

  DateTime? _dateTimeFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  String _formatResolvedAt(Object? value) {
    final dateTime = _dateTimeFrom(value)?.toLocal();
    if (dateTime == null) return "Time unavailable";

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
        "${monthNames[dateTime.month - 1]} ${dateTime.day}, ${dateTime.year}";
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, "0");
    final period = dateTime.hour < 12 ? "AM" : "PM";
    return "$date • $hour:$minute $period";
  }

  String _reportValue(Object? value) {
    final text = value?.toString().trim() ?? "";
    return text.isEmpty ? "Not specified" : text;
  }

  String _formatEventAt(Object? value) {
    final dateTime = _dateTimeFrom(value)?.toLocal();
    if (dateTime == null) return "Time unavailable";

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
        "${monthNames[dateTime.month - 1]} ${dateTime.day}, ${dateTime.year}";
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, "0");
    final period = dateTime.hour < 12 ? "AM" : "PM";
    return "$date • $hour:$minute $period";
  }

  Future<void> _openModerationNotification(NotificationModel notification) {
    if (notification.type == 'reportingSuspensionExpired') {
      return showDialog<void>(
        context: context,
        builder: (_) =>
            SuspensionExpirationNotificationDetails(notification: notification),
      );
    }
    final isSuspension = notification.type == 'reportingSuspended';
    const liftReasonLabel = '\n\nReason for lifting suspension:\n';
    final liftReasonIndex = notification.type == 'reportingSuspensionLifted'
        ? notification.message.indexOf(liftReasonLabel)
        : -1;
    final startedAt = notification.suspensionStartedAt;
    final durationDays = notification.durationDays;
    final endsAt = startedAt != null && durationDays != null
        ? startedAt.add(Duration(days: durationDays))
        : null;

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isSuspension
              ? 'Reporting Temporarily Suspended'
              : 'Reporting Suspension Lifted',
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: isSuspension
                  ? [
                      const Text(
                        'Reason',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        notification.reason?.trim().isNotEmpty == true
                            ? notification.reason!
                            : 'Reason unavailable',
                      ),
                      if (notification.explanation?.trim().isNotEmpty ==
                          true) ...[
                        const SizedBox(height: AppSpacing.standard),
                        const Text(
                          'Explanation',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 5),
                        Text(notification.explanation!),
                      ],
                      const SizedBox(height: AppSpacing.standard),
                      _ModerationDetailRow(
                        label: 'Suspension',
                        value: '#${notification.suspensionNumber ?? '-'}',
                      ),
                      _ModerationDetailRow(
                        label: 'Duration',
                        value: durationDays == null
                            ? 'Unavailable'
                            : '$durationDays ${durationDays == 1 ? 'day' : 'days'}',
                      ),
                      _ModerationDetailRow(
                        label: 'Started',
                        value: _formatEventAt(startedAt),
                      ),
                      _ModerationDetailRow(
                        label: 'Ends',
                        value: _formatEventAt(endsAt),
                      ),
                      const SizedBox(height: AppSpacing.medium),
                      const Text(
                        'You can still use BARANGUARD, but you cannot submit '
                        'new reports until the suspension ends or is lifted '
                        'early.',
                      ),
                    ]
                  : [
                      Text(
                        liftReasonIndex >= 0
                            ? notification.message.substring(0, liftReasonIndex)
                            : notification.message.trim().isNotEmpty
                            ? notification.message
                            : 'Your reporting access has been restored. You can '
                                  'submit new reports again.',
                      ),
                      const SizedBox(height: AppSpacing.standard),
                      if (liftReasonIndex >= 0)
                        _ModerationDetailRow(
                          label: 'Reason for lifting suspension',
                          value: notification.message.substring(
                            liftReasonIndex + liftReasonLabel.length,
                          ),
                        ),
                      _ModerationDetailRow(
                        label: 'Suspension',
                        value: '#${notification.suspensionNumber ?? '-'}',
                      ),
                      _ModerationDetailRow(
                        label: 'Lifted',
                        value: _formatEventAt(notification.liftedAt),
                      ),
                    ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showReportDetailsMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _openNotificationReportDetails(
    String reportId,
    String notificationStatus,
  ) async {
    if (reportId.isEmpty || _openingReportIds.contains(reportId)) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      _showReportDetailsMessage(
        "Please log in again to view these report details.",
      );
      return;
    }

    setState(() => _openingReportIds.add(reportId));
    try {
      final report = await FirebaseFirestore.instance
          .collection("reports")
          .doc(reportId)
          .get();
      if (!mounted) return;

      final data = report.data();
      if (!report.exists || data == null) {
        _showReportDetailsMessage(
          "These report details are no longer available.",
        );
        return;
      }
      if (data["userId"]?.toString() != currentUser.uid) {
        _showReportDetailsMessage("These report details are unavailable.");
        return;
      }
      if (notificationStatus == "Removed" && data["isRemoved"] != true) {
        _showReportDetailsMessage("These removal details are unavailable.");
        return;
      }

      final category = _reportValue(data["category"]);
      final purokSubdivision = _reportValue(data["purokSubdivision"]);
      final description = _reportValue(data["description"]);
      final imageUrl = data["imageUrl"]?.toString().trim() ?? "";
      final isRemovedNotification = notificationStatus == "Removed";
      final statusColor = isRemovedNotification
          ? AppColors.error
          : AppColors.inProgress;
      final statusIcon = isRemovedNotification
          ? Icons.remove_circle_outline
          : Icons.sync;
      final statusLabel = isRemovedNotification
          ? "Report Removed"
          : "In Progress";
      final eventTime = _formatEventAt(
        isRemovedNotification ? data["removedAt"] : data["inProgressAt"],
      );
      final removedReason = data["removedReason"]?.toString().trim() ?? "";
      final removedExplanation =
          data["removedExplanation"]?.toString().trim() ?? "";

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            isRemovedNotification ? "Report Removed" : "Report Update",
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "INCIDENT INFORMATION",
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  const Text(
                    "Incident Photo",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  _NotificationIncidentPhoto(imageUrl: imageUrl),
                  const SizedBox(height: AppSpacing.standard),
                  const Text(
                    "Category",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(category),
                  const SizedBox(height: AppSpacing.standard),
                  const Text(
                    "Purok / Subdivision",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(purokSubdivision),
                  const SizedBox(height: AppSpacing.standard),
                  const Text(
                    "Description",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(description),
                  const SizedBox(height: AppSpacing.standard),
                  const Divider(color: AppColors.border),
                  const SizedBox(height: AppSpacing.medium),
                  Text(
                    isRemovedNotification ? "REMOVAL INFORMATION" : "STATUS",
                    style: const TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.standard),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(statusIcon, color: statusColor, size: 24),
                        const SizedBox(width: AppSpacing.small),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                statusLabel,
                                style: TextStyle(
                                  color: AppColors.statusText(statusColor),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xSmall),
                              Text(
                                eventTime,
                                style: Theme.of(dialogContext)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppColors.secondaryText),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isRemovedNotification) ...[
                    const SizedBox(height: AppSpacing.standard),
                    const Text(
                      "Reason",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      removedReason.isEmpty
                          ? "Reason unavailable"
                          : removedReason,
                    ),
                    if (removedExplanation.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.standard),
                      const Text(
                        "Explanation",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 5),
                      Text(removedExplanation),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Close"),
            ),
          ],
        ),
      );
    } catch (error) {
      debugPrint("Open notification report details error: $error");
      _showReportDetailsMessage(
        "Unable to load these report details. Please try again.",
      );
    } finally {
      if (mounted) {
        setState(() => _openingReportIds.remove(reportId));
      }
    }
  }

  Future<void> _openResolvedReport(String reportId) async {
    if (reportId.isEmpty || _openingReportIds.contains(reportId)) return;
    setState(() => _openingReportIds.add(reportId));

    try {
      final report = await FirebaseFirestore.instance
          .collection("reports")
          .doc(reportId)
          .get();
      if (!mounted) return;

      final data = report.data();
      if (data == null) {
        throw Exception("Report not found.");
      }

      final category = _reportValue(data["category"]);
      final purokSubdivision = _reportValue(data["purokSubdivision"]);
      final description = _reportValue(data["description"]);

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text("Report Resolution"),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "Category",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(category),
                  const SizedBox(height: AppSpacing.standard),
                  const Text(
                    "Purok / Subdivision",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(purokSubdivision),
                  const SizedBox(height: AppSpacing.standard),
                  const Text(
                    "Description",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(description),
                  const SizedBox(height: AppSpacing.standard),
                  const Divider(color: AppColors.border),
                  const SizedBox(height: AppSpacing.medium),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.standard),
                    decoration: BoxDecoration(
                      color: AppColors.resolved.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                      border: Border.all(
                        color: AppColors.resolved.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: AppColors.resolved,
                          size: 24,
                        ),
                        const SizedBox(width: AppSpacing.small),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                "Resolved",
                                style: TextStyle(
                                  color: AppColors.resolved,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xSmall),
                              Text(
                                _formatResolvedAt(data["resolvedAt"]),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: AppColors.secondaryText),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if ((data["resolutionImageUrl"]?.toString() ?? "").isEmpty)
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: AppSpacing.standard),
                        Divider(color: AppColors.border),
                        SizedBox(height: AppSpacing.medium),
                        Text("Resolution proof is not available."),
                      ],
                    )
                  else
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
        ),
      );
    } catch (error) {
      debugPrint("Open resolved report error: $error");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Unable to load the resolution details."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _openingReportIds.remove(reportId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Notifications")),

      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        key: ValueKey(_streamRevision),
        stream: _notificationsStream,

        builder: (context, snapshot) {
          if (snapshot.hasError) {
            debugPrint("Notification stream error: ${snapshot.error}");
            _finishRetry();
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 52,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      "Unable to load notifications.",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _isRetrying ? null : _retryNotifications,
                      icon: _isRetrying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                              ),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(_isRetrying ? "Retrying..." : "Retry"),
                    ),
                  ],
                ),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final notifications = snapshot.data?.docs ?? [];
          _finishRetry();

          return NotificationInbox(
            key: ValueKey(FirebaseAuth.instance.currentUser?.uid),
            entries: [
              for (final doc in notifications) (id: doc.id, data: doc.data()),
            ],
            setHidden: _notificationService.setHidden,
            itemBuilder: (context, document, relativeTime) {
              final data = document.data;
              final notification = NotificationModel.fromMap(data);
              final type = notification.type;
              final isSuspension = type == 'reportingSuspended';
              final isLift = type == 'reportingSuspensionLifted';
              final isExpired = type == 'reportingSuspensionExpired';
              final status = notification.status ?? "Pending";

              final isRead = data["isRead"] ?? false;
              final isMarkingRead = _markingAsRead.contains(document.id);
              final reportId = notification.reportId ?? "";
              final isOpeningReport = _openingReportIds.contains(reportId);

              Color statusColor;

              IconData statusIcon;

              if (isSuspension) {
                statusColor = AppColors.error;
                statusIcon = Icons.lock_clock_outlined;
              } else if (isLift || isExpired) {
                statusColor = AppColors.resolved;
                statusIcon = Icons.lock_open_outlined;
              } else if (status == "Resolved") {
                statusColor = AppColors.resolved;
                statusIcon = Icons.check_circle_outline;
              } else if (status == "Removed") {
                statusColor = Colors.red;
                statusIcon = Icons.remove_circle_outline;
              } else if (status == "In Progress") {
                statusColor = AppColors.inProgress;
                statusIcon = Icons.sync;
              } else {
                statusColor = AppColors.pending;
                statusIcon = Icons.schedule;
              }

              return Card(
                margin: EdgeInsets.zero,
                color: isRead ? AppColors.surface : AppColors.primaryContainer,
                child: ListTile(
                  contentPadding: const EdgeInsets.all(AppSpacing.standard),
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                    ),
                    child: Icon(statusIcon, color: statusColor, size: 24),
                  ),
                  title: Text(
                    data["title"]?.toString() ?? "Report Update",
                    style: TextStyle(
                      fontWeight: isRead ? FontWeight.w600 : FontWeight.w700,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.small),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data["message"]?.toString() ?? "",
                          style: const TextStyle(height: 1.45),
                        ),
                        const SizedBox(height: AppSpacing.small),
                        Text(
                          relativeTime,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.medium),
                        Wrap(
                          spacing: AppSpacing.small,
                          runSpacing: AppSpacing.small,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.medium,
                                vertical: AppSpacing.xSmall,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Text(
                                isSuspension
                                    ? 'Suspended'
                                    : isLift || isExpired
                                    ? 'Access Restored'
                                    : status,
                                style: TextStyle(
                                  color: AppColors.statusText(statusColor),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (!isRead)
                              const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    size: 8,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: AppSpacing.xSmall),
                                  Text(
                                    "Unread",
                                    style: TextStyle(
                                      color: AppColors.primaryDark,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  trailing: isMarkingRead || isOpeningReport
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.3),
                        )
                      : !isRead
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,

                  onTap: () async {
                    if (isOpeningReport) return;
                    if (!isRead && !isMarkingRead) {
                      await _markAsRead(document.id);
                    }
                    if ((isSuspension || isLift || isExpired) && mounted) {
                      await _openModerationNotification(notification);
                    } else if (status == "Resolved" && mounted) {
                      await _openResolvedReport(reportId);
                    } else if ((status == "In Progress" ||
                            status == "Removed") &&
                        mounted) {
                      await _openNotificationReportDetails(reportId, status);
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

@visibleForTesting
class SuspensionExpirationNotificationDetails extends StatelessWidget {
  const SuspensionExpirationNotificationDetails({
    required this.notification,
    super.key,
  });
  final NotificationModel notification;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(notification.title),
    content: SingleChildScrollView(child: Text(notification.message)),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class _ModerationDetailRow extends StatelessWidget {
  const _ModerationDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.standard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          Text(value),
        ],
      ),
    );
  }
}

class _NotificationIncidentPhoto extends StatelessWidget {
  const _NotificationIncidentPhoto({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    Widget unavailable() => Container(
      color: AppColors.subtleSurface,
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: AppColors.secondaryText),
          SizedBox(height: AppSpacing.xSmall),
          Text(
            "Image unavailable",
            style: TextStyle(color: AppColors.secondaryText),
          ),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.medium),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: imageUrl.isEmpty
            ? unavailable()
            : Semantics(
                button: true,
                label: 'Open incident photo full screen',
                child: GestureDetector(
                  onTap: () => FullScreenReportImage.open(context, imageUrl),
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) =>
                        progress == null
                        ? child
                        : Container(
                            color: AppColors.subtleSurface,
                            alignment: Alignment.center,
                            child: const SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                          ),
                    errorBuilder: (context, error, stackTrace) => unavailable(),
                  ),
                ),
              ),
      ),
    );
  }
}
