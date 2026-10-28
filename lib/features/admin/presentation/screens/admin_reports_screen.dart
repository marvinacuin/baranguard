import 'package:baranguard/features/reports/widgets/report_card_content.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:baranguard/features/admin/moderation/services/citizen_moderation_service.dart';
import 'package:baranguard/features/admin/services/incident_group_service.dart';
import 'package:baranguard/features/reports/services/cloudinary_service.dart';
import 'package:baranguard/features/reports/widgets/resolution_proof_section.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';
import 'package:baranguard/features/reports/widgets/report_status_timeline.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';

import 'admin_map_screen.dart';
import 'admin_related_reports_screen.dart';
import 'admin_removed_reports_screen.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final CloudinaryService _cloudinaryService = CloudinaryService();

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _resolutionNoteController =
      TextEditingController();
  final TextEditingController _removalExplanationController =
      TextEditingController();

  String selectedFilter = "All";
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  NetworkStatus _networkStatus = NetworkStatus.checking;
  bool _isRetrying = false;
  int _streamRevision = 0;
  final Set<String> _updatingReportIds = {};
  final Set<String> _removingReportIds = {};

  @override
  void initState() {
    super.initState();
    _networkStatus = _connectivityService.status;
    _connectivityService.addListener(_onNetworkChanged);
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
      if (status == NetworkStatus.online) _streamRevision++;
    });
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_onNetworkChanged);
    _searchController.dispose();
    _resolutionNoteController.dispose();
    _removalExplanationController.dispose();
    super.dispose();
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
            "Unable to load reports. Please check your internet connection.",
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

  // =========================
  // STATUS COLOR
  // =========================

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

  // =========================
  // UPDATE STATUS
  // =========================

  Future<_ResolutionProof?> _requestResolutionProof(
    BuildContext context,
  ) async {
    _resolutionNoteController.clear();
    final picker = ImagePicker();
    File? selectedImage;
    var isSelectingImage = false;
    String? noteError;

    final proof = await showDialog<_ResolutionProof>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> selectImage(ImageSource source) async {
            if (isSelectingImage) return;
            setDialogState(() => isSelectingImage = true);
            try {
              final image = await picker.pickImage(
                source: source,
                imageQuality: 85,
              );
              if (!dialogContext.mounted) return;
              if (image != null) {
                setDialogState(() => selectedImage = File(image.path));
              }
            } catch (error) {
              if (!dialogContext.mounted) return;
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(
                  content: Text(
                    "Unable to select the resolution proof photo. Please try again.",
                  ),
                  backgroundColor: Colors.red,
                ),
              );
            } finally {
              if (dialogContext.mounted) {
                setDialogState(() => isSelectingImage = false);
              }
            }
          }

          return AlertDialog(
            title: const Text("Resolve Report"),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Resolution Proof Photo",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    if (selectedImage != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.file(selectedImage!, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: isSelectingImage
                              ? null
                              : () => selectImage(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text("Take Photo"),
                        ),
                        OutlinedButton.icon(
                          onPressed: isSelectingImage
                              ? null
                              : () => selectImage(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text("Choose Photo"),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _resolutionNoteController,
                      maxLines: 3,
                      onChanged: (value) {
                        if (noteError != null && value.trim().length >= 20) {
                          setDialogState(() => noteError = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: "Resolution Note *",
                        errorText: noteError,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSelectingImage
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: selectedImage == null || isSelectingImage
                    ? null
                    : () {
                        final note = _resolutionNoteController.text.trim();
                        if (note.length < 20) {
                          setDialogState(() {
                            noteError = "Enter at least 20 characters.";
                          });
                          return;
                        }
                        Navigator.pop(
                          dialogContext,
                          _ResolutionProof(image: selectedImage!, note: note),
                        );
                      },
                child: const Text("Confirm Resolved"),
              ),
            ],
          );
        },
      ),
    );

    return proof;
  }

  Future<void> updateStatus(
    BuildContext context,
    String documentId,
    String currentStatus,
  ) async {
    final nextStatus = switch (currentStatus) {
      "Pending" => "In Progress",
      "In Progress" => "Resolved",
      _ => null,
    };
    if (nextStatus == null) return;

    final screenMessenger = ScaffoldMessenger.of(this.context);
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Update Report Status"),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusTransitionValue(
                    label: "Current Status",
                    status: currentStatus,
                  ),
                  const SizedBox(height: AppSpacing.standard),
                  _StatusTransitionValue(
                    label: "New Status",
                    status: nextStatus,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, nextStatus),
              child: Text(
                nextStatus == "Resolved"
                    ? "Continue to Resolution"
                    : "Confirm Update",
              ),
            ),
          ],
        );
      },
    );

    // =========================
    // NO CHANGE
    // =========================

    if (result == null || result == currentStatus) {
      return;
    }
    if (!context.mounted) return;

    _ResolutionProof? resolutionProof;
    if (result == "Resolved") {
      resolutionProof = await _requestResolutionProof(context);
      if (resolutionProof == null) return;
    }

    if (!mounted || !context.mounted) return;

    if (_updatingReportIds.contains(documentId)) return;
    setState(() => _updatingReportIds.add(documentId));

    try {
      // =========================
      // GET REPORT
      // =========================

      final reportDocument = await _firestore
          .collection("reports")
          .doc(documentId)
          .get();

      if (!reportDocument.exists) {
        throw Exception("Report no longer exists.");
      }

      final reportData = reportDocument.data();

      if (reportData == null) {
        throw Exception("Report data is unavailable.");
      }
      if (isReportRemoved(reportData)) {
        throw StateError("Removed reports cannot be updated.");
      }
      if (isGroupedReport(reportData)) {
        throw StateError(
          "Grouped report statuses must be managed through related reports.",
        );
      }
      if (reportData["status"] != currentStatus) {
        throw StateError("Report status has already changed.");
      }

      // =========================
      // UPDATE REPORT STATUS
      // =========================

      final updateData = <String, dynamic>{
        "status": result,
        "updatedAt": FieldValue.serverTimestamp(),
      };

      if (result == "In Progress") {
        updateData["inProgressAt"] = FieldValue.serverTimestamp();
      }

      if (result == "Resolved" && resolutionProof != null) {
        final resolutionNote = resolutionProof.note.trim();
        if (resolutionNote.length < 20) {
          throw ArgumentError(
            "Resolution Note must contain at least 20 characters.",
          );
        }
        String resolutionImageUrl;
        try {
          resolutionImageUrl = await _cloudinaryService.uploadReportImage(
            resolutionProof.image,
          );
        } catch (error) {
          debugPrint("Resolution proof upload error: $error");
          if (!mounted) return;
          screenMessenger.showSnackBar(
            const SnackBar(
              content: Text(
                "Unable to upload resolution proof. Please try again.",
              ),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        updateData.addAll({
          "resolutionImageUrl": resolutionImageUrl,
          "resolutionNote": resolutionNote,
          "resolvedAt": FieldValue.serverTimestamp(),
        });
      }

      // =========================
      // CREATE NOTIFICATION
      // =========================

      String title;
      String message;

      if (result == "In Progress") {
        title = "Report In Progress";

        message =
            "Your report is now In Progress. "
            "The barangay is currently working on this issue.";
      } else if (result == "Resolved") {
        title = "Report Resolved";

        message =
            "Your report has been marked as resolved. "
            "Tap to view the resolution proof.";
      } else {
        title = "Report Status Updated";

        message = "Your report status has been updated to Pending.";
      }

      final reportReference = _firestore.collection("reports").doc(documentId);
      final notificationReference = _firestore
          .collection("notifications")
          .doc();

      await _firestore.runTransaction((transaction) async {
        final currentReportDocument = await transaction.get(reportReference);

        if (!currentReportDocument.exists) {
          throw Exception("Report no longer exists.");
        }

        final currentReportData = currentReportDocument.data();

        if (currentReportData == null) {
          throw Exception("Report data is unavailable.");
        }
        if (isReportRemoved(currentReportData)) {
          throw StateError("Removed reports cannot be updated.");
        }
        if (isGroupedReport(currentReportData)) {
          throw StateError(
            "Grouped report statuses must be managed through related reports.",
          );
        }
        if (currentReportData["status"] != currentStatus) {
          throw StateError("Report status has already changed.");
        }

        final userId = currentReportData["userId"]?.toString();

        if (userId == null || userId.isEmpty) {
          throw Exception(
            "Unable to find the citizen who submitted this report.",
          );
        }

        transaction.update(reportReference, updateData);
        transaction.set(notificationReference, {
          "notificationId": notificationReference.id,
          "userId": userId,
          "reportId": documentId,
          "title": title,
          "message": message,
          "status": result,
          "createdAt": FieldValue.serverTimestamp(),
          "isRead": false,
        });
      });

      // =========================
      // SUCCESS MESSAGE
      // =========================

      if (!mounted) return;

      screenMessenger.showSnackBar(
        SnackBar(
          content: Text("Report status updated to $result"),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      debugPrint("Admin report status update error: $e");
      if (!mounted) return;

      screenMessenger.showSnackBar(
        SnackBar(
          content: Text("Unable to update report status. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingReportIds.remove(documentId));
      }
    }
  }

  static const _removalReasons = <String>[
    "Duplicate",
    "False / Invalid Report",
    "Inappropriate Content",
    "Test / Accidental Report",
    "Other",
  ];

  Future<_RemovalRequest?> _requestRemovalReason() async {
    _removalExplanationController.clear();
    final formKey = GlobalKey<FormState>();
    String? selectedReason;

    return showDialog<_RemovalRequest>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Remove Report?"),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "This report will be removed from active records. "
                      "The original report will be kept for audit purposes.",
                    ),
                    const SizedBox(height: AppSpacing.standard),
                    DropdownButtonFormField<String>(
                      initialValue: selectedReason,
                      isExpanded: true,
                      itemHeight: null,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.primaryText,
                      ),
                      dropdownColor: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                      icon: const Icon(Icons.arrow_drop_down),
                      iconEnabledColor: AppColors.secondaryText,
                      decoration: const InputDecoration(
                        labelText: "Reason",
                        prefixIcon: Icon(Icons.policy_outlined),
                      ),
                      items: _removalReasons
                          .map(
                            (reason) => DropdownMenuItem(
                              value: reason,
                              child: Text(
                                reason,
                                softWrap: true,
                                style: TextStyle(
                                  color: reason == selectedReason
                                      ? AppColors.primaryDark
                                      : AppColors.primaryText,
                                  fontWeight: reason == selectedReason
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setDialogState(() => selectedReason = value);
                      },
                      validator: (value) => value == null
                          ? "Please select a removal reason."
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.standard),
                    TextFormField(
                      controller: _removalExplanationController,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: selectedReason == "Other"
                            ? "Explanation"
                            : "Explanation (Optional)",
                      ),
                      validator: (value) {
                        if (selectedReason == "Other" &&
                            (value == null || value.trim().isEmpty)) {
                          return "Please explain why this report is being removed.";
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(
                  dialogContext,
                  _RemovalRequest(
                    reason: selectedReason!,
                    explanation: _removalExplanationController.text.trim(),
                  ),
                );
              },
              child: const Text("Remove Report"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeReport(
    QueryDocumentSnapshot document,
    _RemovalRequest request,
  ) async {
    if (_removingReportIds.contains(document.id)) return;

    final admin = FirebaseAuth.instance.currentUser;
    if (admin == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please log in again before removing a report."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _removingReportIds.add(document.id));
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final reportRef = _firestore.collection("reports").doc(document.id);
    final notificationRef = _firestore.collection("notifications").doc();
    var removalSucceeded = false;

    final loadingDialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (dialogContext) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: AppSpacing.standard),
                Text(
                  "Removing report...",
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SizedBox(height: AppSpacing.small),
                Text("Please wait."),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      await _firestore.runTransaction((transaction) async {
        final reportSnapshot = await transaction.get(reportRef);
        final reportData = reportSnapshot.data();
        if (!reportSnapshot.exists || reportData == null) {
          throw StateError("Report no longer exists.");
        }

        final status = reportData["status"]?.toString() ?? "Pending";
        if (status != "Pending" && status != "In Progress") {
          throw StateError("Resolved reports cannot be removed.");
        }
        if (isReportRemoved(reportData)) {
          throw StateError("Report is already removed.");
        }
        if (isGroupedReport(reportData)) {
          throw StateError("Grouped reports cannot be removed individually.");
        }

        final userId = reportData["userId"]?.toString() ?? "";
        if (userId.isEmpty) {
          throw StateError("Report owner is unavailable.");
        }

        transaction.update(reportRef, {
          "isRemoved": true,
          "removedReason": request.reason,
          "removedExplanation": request.explanation,
          "removedAt": FieldValue.serverTimestamp(),
          "removedBy": admin.uid,
          "updatedAt": FieldValue.serverTimestamp(),
        });

        final explanationText = request.explanation.isEmpty
            ? ""
            : " Explanation: ${request.explanation}";
        transaction.set(notificationRef, {
          "notificationId": notificationRef.id,
          "userId": userId,
          "reportId": document.id,
          "title": "Report Removed",
          "message":
              "Your report was removed from active records because it was "
              "marked as ${request.reason}.$explanationText",
          "status": "Removed",
          "createdAt": FieldValue.serverTimestamp(),
          "isRead": false,
        });
      });
      removalSucceeded = true;
    } catch (error) {
      debugPrint("Admin report removal error: $error");
    } finally {
      if (navigator.mounted) {
        navigator.pop();
        await loadingDialog;
      }
      if (mounted) {
        setState(() => _removingReportIds.remove(document.id));
      }
    }

    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          removalSucceeded
              ? "Report removed from active records."
              : "Unable to remove the report. Please try again.",
        ),
        backgroundColor: removalSucceeded ? Colors.green : Colors.red,
      ),
    );
  }

  // =========================
  // VIEW ON MAP
  // =========================

  void viewOnMap(BuildContext context, QueryDocumentSnapshot document) {
    final data = document.data() as Map<String, dynamic>;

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
        builder: (_) =>
            AdminMapScreen(latitude: latitude, longitude: longitude),
      ),
    );
  }

  // =========================
  // REPORT DETAILS
  // =========================

  Future<void> getDirections(
    BuildContext context,
    QueryDocumentSnapshot document,
  ) async {
    final data = document.data() as Map<String, dynamic>;
    final rawLatitude = data["latitude"];
    final rawLongitude = data["longitude"];
    if (rawLatitude is! num || rawLongitude is! num) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("This report has no valid location.")),
      );
      return;
    }

    final latitude = rawLatitude.toDouble();
    final longitude = rawLongitude.toDouble();
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("This report has no valid location.")),
      );
      return;
    }

    final destination = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '$latitude,$longitude',
    });
    var opened = false;
    try {
      opened = await launchUrl(
        destination,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Launch failures and exceptions use the same user-facing message.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Unable to open Google Maps directions. Please try again."),
        ),
      );
    }
  }

  Future<void> showReportDetails(
    BuildContext context,
    QueryDocumentSnapshot document,
  ) async {
    final data = document.data() as Map<String, dynamic>;

    final category = data["category"]?.toString() ?? "Unknown Issue";

    final description = data["description"]?.toString() ?? "No description";

    final purokSubdivision =
        data["purokSubdivision"]?.toString() ?? "Not specified";

    final imageUrl = data["imageUrl"]?.toString() ?? "";

    final status = data["status"]?.toString() ?? "Pending";
    final isGrouped = isGroupedReport(data);
    final canLinkReports =
        !isGrouped &&
        !isReportRemoved(data) &&
        (status == "Pending" || status == "In Progress");
    final canRemove =
        !isReportRemoved(data) &&
        !isGrouped &&
        !_removingReportIds.contains(document.id) &&
        (status == "Pending" || status == "In Progress");

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(category),

          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (imageUrl.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Semantics(
                          button: true,
                          label: 'Open incident photo full screen',
                          child: GestureDetector(
                            onTap: () =>
                                FullScreenReportImage.open(context, imageUrl),
                            child: Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              loadingBuilder:
                                  (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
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
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  color: AppColors.subtleSurface,
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                    size: 44,
                                    color: AppColors.secondaryText,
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
                    "Description",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 5),

                  Text(description),

                  const SizedBox(height: 16),

                  const Text(
                    "Purok / Subdivision",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 5),

                  Text(purokSubdivision),

                  const SizedBox(height: 16),

                  const Divider(color: AppColors.border),

                  const SizedBox(height: 12),

                  ReportStatusTimeline(reportData: data),

                  ResolutionProofSection(reportData: data),
                  if (isGrouped) ...[
                    const SizedBox(height: AppSpacing.standard),
                    const Divider(color: AppColors.border),
                    const SizedBox(height: AppSpacing.medium),
                    RelatedIncidentSummary(
                      incidentGroupId: data["incidentGroupId"].toString(),
                      primaryReportId:
                          data["primaryReportId"]?.toString() ?? document.id,
                    ),
                  ],
                ],
              ),
            ),
          ),

          actions: [
            if (canLinkReports)
              TextButton.icon(
                onPressed: () async {
                  final relatedReportsChanged = await Navigator.push<bool>(
                    dialogContext,
                    MaterialPageRoute(
                      builder: (_) => AdminRelatedReportsScreen(
                        primaryReportId: document.id,
                        primaryReportData: data,
                      ),
                    ),
                  );
                  if (relatedReportsChanged == true && dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                },
                icon: const Icon(Icons.link),
                label: const Text("Manage Related Reports"),
              ),
            if (canRemove)
              TextButton.icon(
                onPressed: () async {
                  final request = await _requestRemovalReason();
                  if (request == null || !mounted || !dialogContext.mounted) {
                    return;
                  }
                  Navigator.pop(dialogContext);
                  await _removeReport(document, request);
                },
                icon: const Icon(Icons.manage_accounts_outlined),
                label: const Text("Remove Report"),
              ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text("Close"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Report Management"),
        actions: [
          IconButton(
            tooltip: "Removed Reports",
            style: IconButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AdminRemovedReportsScreen(),
                ),
              );
            },
            icon: const Icon(Icons.inventory_2_outlined),
          ),
        ],
      ),

      body: _networkStatus == NetworkStatus.checking
          ? const Center(child: CircularProgressIndicator())
          : _networkStatus == NetworkStatus.offline
          ? _offlineState()
          : NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      // =========================
                      // SEARCH
                      // =========================
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.standard,
                          AppSpacing.standard,
                          AppSpacing.standard,
                          AppSpacing.medium,
                        ),

                        child: TextField(
                          controller: _searchController,

                          onChanged: (_) {
                            setState(() {});
                          },

                          decoration: InputDecoration(
                            hintText: "Search reports...",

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

                      // =========================
                      // FILTERS
                      // =========================
                      SizedBox(
                        height: 48,

                        child: ListView(
                          scrollDirection: Axis.horizontal,

                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.standard,
                          ),

                          children:
                              ["All", "Pending", "In Progress", "Resolved"].map(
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
              // REPORTS
              // =========================
              body: StreamBuilder<QuerySnapshot>(
                key: ValueKey(_streamRevision),
                stream: _firestore.collection("reports").snapshots(),

                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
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
                              "Unable to load reports.",
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _retry,
                              icon: const Icon(Icons.refresh),
                              label: const Text("Retry"),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const SizedBox();
                  }

                  final search = _searchController.text.trim().toLowerCase();

                  final reports = snapshot.data!.docs.where((document) {
                    final data = document.data() as Map<String, dynamic>;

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
                    final aData = a.data() as Map<String, dynamic>;
                    final bData = b.data() as Map<String, dynamic>;
                    return _reportActivityTime(
                      bData,
                    ).compareTo(_reportActivityTime(aData));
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

                      final data = document.data() as Map<String, dynamic>;

                      final rawUserId = data["userId"];
                      final userId = rawUserId is String
                          ? rawUserId.trim()
                          : '';
                      final anonymousCitizenId = userId.isEmpty
                          ? null
                          : CitizenModerationService.anonymousDisplayId(userId);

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
                                  if (anonymousCitizenId != null) ...[
                                    Text(
                                      anonymousCitizenId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.secondaryText,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.small),
                                  ],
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
                                      final buttons = <Widget>[
                                        OutlinedButton.icon(
                                          onPressed: () {
                                            showReportDetails(
                                              context,
                                              document,
                                            );
                                          },
                                          icon: const Icon(
                                            Icons.visibility_outlined,
                                            size: 17,
                                          ),
                                          label: const Text(
                                            "Details",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () {
                                            viewOnMap(context, document);
                                          },
                                          icon: const Icon(
                                            Icons.map_outlined,
                                            size: 17,
                                          ),
                                          label: const Text(
                                            "Map",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (!isGroupedReport(data))
                                          ElevatedButton.icon(
                                            onPressed:
                                                _updatingReportIds.contains(
                                                      document.id,
                                                    ) ||
                                                    _removingReportIds.contains(
                                                      document.id,
                                                    ) ||
                                                    (status != "Pending" &&
                                                        status != "In Progress")
                                                ? null
                                                : () {
                                                    updateStatus(
                                                      context,
                                                      document.id,
                                                      status.toString(),
                                                    );
                                                  },
                                            icon:
                                                _updatingReportIds.contains(
                                                  document.id,
                                                )
                                                ? const SizedBox(
                                                    width: 17,
                                                    height: 17,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2.2,
                                                        ),
                                                  )
                                                : const Icon(
                                                    Icons.edit_outlined,
                                                    size: 17,
                                                  ),
                                            label: Text(
                                              _updatingReportIds.contains(
                                                    document.id,
                                                  )
                                                  ? "Updating..."
                                                  : status == "Resolved"
                                                  ? "Resolved"
                                                  : status == "Pending" ||
                                                        status == "In Progress"
                                                  ? "Update"
                                                  : "Update Unavailable",
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ];
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          ReportCardActions(
                                            details: buttons[0],
                                            map: buttons[1],
                                          ),
                                          if (buttons.length > 2) ...[
                                            const SizedBox(height: AppSpacing.small),
                                            buttons[2],
                                          ],
                                        ],
                                      );
                                    },
                                  ),
                                  if (status == "Pending" || status == "In Progress") ...[
                                    const SizedBox(height: AppSpacing.small),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: () => getDirections(context, document),
                                        icon: const Icon(Icons.directions_outlined, size: 17),
                                        label: const Text(
                                          "Get Directions",
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ],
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

class _ResolutionProof {
  final File image;
  final String note;

  const _ResolutionProof({required this.image, required this.note});
}

class _StatusTransitionValue extends StatelessWidget {
  const _StatusTransitionValue({required this.label, required this.status});

  final String label;
  final String status;

  Color get _statusColor => switch (status) {
    "Pending" => AppColors.pending,
    "In Progress" => AppColors.inProgress,
    "Resolved" => AppColors.resolved,
    _ => AppColors.secondaryText,
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: AppColors.secondaryText,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xSmall),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.standard,
            vertical: AppSpacing.medium,
          ),
          decoration: BoxDecoration(
            color: _statusColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadii.medium),
            border: Border.all(color: _statusColor.withValues(alpha: 0.28)),
          ),
          child: Text(
            status,
            style: TextStyle(
              color: AppColors.statusText(_statusColor),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _RemovalRequest {
  final String reason;
  final String explanation;

  const _RemovalRequest({required this.reason, required this.explanation});
}
