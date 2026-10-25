import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import 'package:baranguard/core/theme/app_spacing.dart';
import 'package:baranguard/features/admin/services/incident_group_service.dart';
import 'package:baranguard/features/reports/services/cloudinary_service.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';

class AdminRelatedReportsScreen extends StatefulWidget {
  const AdminRelatedReportsScreen({
    super.key,
    required this.primaryReportId,
    required this.primaryReportData,
  });

  final String primaryReportId;
  final Map<String, dynamic> primaryReportData;

  @override
  State<AdminRelatedReportsScreen> createState() =>
      _AdminRelatedReportsScreenState();
}

class _AdminRelatedReportsScreenState extends State<AdminRelatedReportsScreen> {
  static const double _nearbyPriorityDistanceMeters = 30.0;

  final IncidentGroupService _groupService = IncidentGroupService();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _reports;
  final Set<String> _selectedReportIds = {};
  bool _isLinking = false;

  @override
  void initState() {
    super.initState();
    _reports = _groupService.watchReports();
  }

  bool _isCandidate(QueryDocumentSnapshot<Map<String, dynamic>> document) {
    if (document.id == widget.primaryReportId) return false;
    final data = document.data();
    if (!isEligibleIncidentGroupStatus(data) ||
        data["isRemoved"] == true ||
        isGroupedReport(data)) {
      return false;
    }
    return data["category"]?.toString() ==
        widget.primaryReportData["category"]?.toString();
  }

  void _toggleSelection(String reportId) {
    if (_isLinking) return;
    if (_selectedReportIds.contains(reportId)) {
      setState(() => _selectedReportIds.remove(reportId));
      return;
    }
    if (_selectedReportIds.length >=
        IncidentGroupService.maximumGroupSize - 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("A related incident can contain up to 20 reports."),
        ),
      );
      return;
    }
    setState(() => _selectedReportIds.add(reportId));
  }

  Future<void> _confirmLinking() async {
    if (_isLinking || _selectedReportIds.isEmpty) return;

    var isConfirming = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Link as Same Incident?"),
          content: Text(
            "You are linking ${_selectedReportIds.length + 1} reports as the "
            "same incident. This will not change their current statuses.",
          ),
          actions: [
            TextButton(
              onPressed: isConfirming
                  ? null
                  : () => Navigator.pop(dialogContext, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: isConfirming
                  ? null
                  : () {
                      if (isConfirming) return;
                      isConfirming = true;
                      setDialogState(() {});
                      Navigator.pop(dialogContext, true);
                    },
              child: const Text("Confirm"),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isLinking = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    final loadingDialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const PopScope(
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
                  "Linking reports...",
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

    var succeeded = false;
    try {
      await _groupService.linkReports(
        primaryReportId: widget.primaryReportId,
        selectedReportIds: _selectedReportIds.toList(growable: false),
      );
      succeeded = true;
    } catch (error) {
      debugPrint("Related report linking error: $error");
    } finally {
      if (navigator.mounted) {
        navigator.pop();
        await loadingDialog;
      }
      if (mounted) setState(() => _isLinking = false);
    }

    if (!mounted) return;
    if (succeeded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Reports linked as the same incident."),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Unable to link the selected reports. Please refresh and try again.",
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Manage Related Reports")),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _reports,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const _RelatedReportsMessage(
              icon: Icons.error_outline,
              title: "Unable to load report candidates.",
              message: "Please check your connection and try again.",
            );
          }

          final candidates =
              (snapshot.data?.docs ?? [])
                  .where(_isCandidate)
                  .map(
                    (document) => _RelatedReportCandidate(
                      document: document,
                      distanceMeters: _distanceFromPrimary(document.data()),
                    ),
                  )
                  .toList()
                ..sort(_compareCandidates);

          if (candidates.isEmpty) {
            return const _RelatedReportsMessage(
              icon: Icons.link_off_outlined,
              title: "No related report candidates found.",
              message:
                  "No eligible reports currently match this report's "
                  "category.",
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.standard,
                  AppSpacing.standard,
                  AppSpacing.standard,
                  AppSpacing.small,
                ),
                child: Text(
                  "Select reports that describe the same real-world incident. "
                  "Their current statuses will not change.",
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.standard,
                    AppSpacing.small,
                    AppSpacing.standard,
                    AppSpacing.large,
                  ),
                  itemCount: candidates.length,
                  itemBuilder: (context, index) {
                    final candidate = candidates[index];
                    final document = candidate.document;
                    return _CandidateCard(
                      reportData: document.data(),
                      selected: _selectedReportIds.contains(document.id),
                      distanceMeters: candidate.distanceMeters,
                      onTap: () => _toggleSelection(document.id),
                    );
                  },
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.standard),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _selectedReportIds.isEmpty || _isLinking
                          ? null
                          : _confirmLinking,
                      icon: const Icon(Icons.link),
                      label: Text(
                        _selectedReportIds.isEmpty
                            ? "Select Related Reports"
                            : "Link as Same Incident (${_selectedReportIds.length + 1})",
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  double? _distanceFromPrimary(Map<String, dynamic> candidate) {
    final primaryLatitude = (widget.primaryReportData["latitude"] as num?)
        ?.toDouble();
    final primaryLongitude = (widget.primaryReportData["longitude"] as num?)
        ?.toDouble();
    final candidateLatitude = (candidate["latitude"] as num?)?.toDouble();
    final candidateLongitude = (candidate["longitude"] as num?)?.toDouble();
    if (!_areValidCoordinates(primaryLatitude, primaryLongitude) ||
        !_areValidCoordinates(candidateLatitude, candidateLongitude)) {
      return null;
    }
    return _haversineDistance(
      primaryLatitude!,
      primaryLongitude!,
      candidateLatitude!,
      candidateLongitude!,
    );
  }

  bool _areValidCoordinates(double? latitude, double? longitude) {
    return latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
  }

  int _compareCandidates(_RelatedReportCandidate a, _RelatedReportCandidate b) {
    final groupComparison = _distanceGroup(
      a.distanceMeters,
    ).compareTo(_distanceGroup(b.distanceMeters));
    if (groupComparison != 0) return groupComparison;

    final aDistance = a.distanceMeters;
    final bDistance = b.distanceMeters;
    if (aDistance != null && bDistance != null) {
      final distanceComparison = aDistance.compareTo(bDistance);
      if (distanceComparison != 0) return distanceComparison;
    }

    final timeComparison = _reportTime(
      b.document.data(),
    ).compareTo(_reportTime(a.document.data()));
    if (timeComparison != 0) return timeComparison;
    return a.document.id.compareTo(b.document.id);
  }

  int _distanceGroup(double? distanceMeters) {
    if (distanceMeters == null) return 2;
    return distanceMeters <= _nearbyPriorityDistanceMeters ? 0 : 1;
  }
}

class _RelatedReportCandidate {
  const _RelatedReportCandidate({
    required this.document,
    required this.distanceMeters,
  });

  final QueryDocumentSnapshot<Map<String, dynamic>> document;
  final double? distanceMeters;
}

class AdminRelatedReportMembersScreen extends StatefulWidget {
  const AdminRelatedReportMembersScreen({
    super.key,
    required this.incidentGroupId,
    required this.primaryReportId,
  });

  final String incidentGroupId;
  final String primaryReportId;

  @override
  State<AdminRelatedReportMembersScreen> createState() =>
      _AdminRelatedReportMembersScreenState();
}

class _AdminRelatedReportMembersScreenState
    extends State<AdminRelatedReportMembersScreen> {
  final IncidentGroupService _groupService = IncidentGroupService();
  final CloudinaryService _cloudinaryService = CloudinaryService();
  final TextEditingController _resolutionNoteController =
      TextEditingController();
  bool _isGroupOperationRunning = false;
  String? _cachedResolutionImageUrl;
  String? _cachedResolutionNote;

  @override
  void dispose() {
    _resolutionNoteController.dispose();
    super.dispose();
  }

  Future<bool> _confirmOperation({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    var isConfirming = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: isConfirming
                  ? null
                  : () => Navigator.pop(dialogContext, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: isConfirming
                  ? null
                  : () {
                      if (isConfirming) return;
                      isConfirming = true;
                      setDialogState(() {});
                      Navigator.pop(dialogContext, true);
                    },
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    );
    return confirmed == true;
  }

  Future<bool> _runWithLoading({
    required String title,
    required Future<void> Function() operation,
  }) async {
    if (_isGroupOperationRunning) return false;
    setState(() => _isGroupOperationRunning = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    final loadingDialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.small),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: AppSpacing.standard),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpacing.small),
                const Text("Please wait."),
              ],
            ),
          ),
        ),
      ),
    );

    var succeeded = false;
    try {
      await operation();
      succeeded = true;
    } catch (error) {
      debugPrint("Related incident operation error: $error");
    } finally {
      if (navigator.mounted) {
        navigator.pop();
        await loadingDialog;
      }
      if (mounted) setState(() => _isGroupOperationRunning = false);
    }
    return succeeded;
  }

  Future<void> _moveGroupToInProgress() async {
    if (_isGroupOperationRunning) return;
    final confirmed = await _confirmOperation(
      title: "Move Group to In Progress?",
      message:
          "All Pending reports in this related incident will move to In "
          "Progress. Reports already In Progress will remain unchanged.",
      confirmLabel: "Update Group",
    );
    if (!confirmed || !mounted) return;

    final succeeded = await _runWithLoading(
      title: "Updating related reports...",
      operation: () async {
        await _groupService.moveGroupToInProgress(
          incidentGroupId: widget.incidentGroupId,
          primaryReportId: widget.primaryReportId,
        );
      },
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          succeeded
              ? "Related reports moved to In Progress."
              : "Related reports changed. Please reopen and try again.",
        ),
        backgroundColor: succeeded ? Colors.green : Colors.red,
      ),
    );
  }

  Future<_GroupResolutionProof?> _requestResolutionProof() async {
    _resolutionNoteController.clear();
    final picker = ImagePicker();
    File? selectedImage;
    var isSelectingImage = false;
    var isConfirmingResolution = false;
    String? noteError;

    return showDialog<_GroupResolutionProof>(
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
              if (image != null) selectedImage = File(image.path);
            } catch (error) {
              debugPrint("Group resolution proof selection error: $error");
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
            title: const Text("Resolve Related Incident"),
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
                    const SizedBox(height: AppSpacing.small),
                    if (selectedImage != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.medium),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.file(selectedImage!, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.small),
                    ],
                    Wrap(
                      spacing: AppSpacing.small,
                      runSpacing: AppSpacing.small,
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
                    const SizedBox(height: AppSpacing.standard),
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
                onPressed: isSelectingImage || isConfirmingResolution
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed:
                    selectedImage == null ||
                        isSelectingImage ||
                        isConfirmingResolution
                    ? null
                    : () {
                        if (isConfirmingResolution) return;
                        final note = _resolutionNoteController.text.trim();
                        if (note.length < 20) {
                          setDialogState(() {
                            noteError = "Enter at least 20 characters.";
                          });
                          return;
                        }
                        isConfirmingResolution = true;
                        setDialogState(() {});
                        Navigator.pop(
                          dialogContext,
                          _GroupResolutionProof(
                            image: selectedImage!,
                            note: note,
                          ),
                        );
                      },
                child: const Text("Confirm Resolved"),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _resolveRelatedIncident() async {
    if (_isGroupOperationRunning) return;

    _GroupResolutionProof? proof;
    if (_cachedResolutionImageUrl == null) {
      proof = await _requestResolutionProof();
      if (proof == null || !mounted) return;
    } else {
      final confirmed = await _confirmOperation(
        title: "Retry Resolution?",
        message:
            "The resolution proof was already uploaded. Retry the Firestore "
            "resolution without uploading it again?",
        confirmLabel: "Retry",
      );
      if (!confirmed || !mounted) return;
    }

    final succeeded = await _runWithLoading(
      title: "Resolving related incident...",
      operation: () async {
        final resolutionNote = (_cachedResolutionImageUrl == null
                ? proof?.note
                : _cachedResolutionNote)
            ?.trim();
        if (resolutionNote == null || resolutionNote.length < 20) {
          throw ArgumentError(
            "Resolution Note must contain at least 20 characters.",
          );
        }
        await _groupService.validateGroupForResolution(
          incidentGroupId: widget.incidentGroupId,
          primaryReportId: widget.primaryReportId,
        );
        var resolutionImageUrl = _cachedResolutionImageUrl;
        if (resolutionImageUrl == null) {
          resolutionImageUrl = await _cloudinaryService.uploadReportImage(
            proof!.image,
          );
          _cachedResolutionImageUrl = resolutionImageUrl;
          _cachedResolutionNote = resolutionNote;
        }
        await _groupService.resolveGroup(
          incidentGroupId: widget.incidentGroupId,
          primaryReportId: widget.primaryReportId,
          resolutionImageUrl: resolutionImageUrl,
          resolutionNote: resolutionNote,
        );
      },
    );
    if (!mounted) return;
    if (succeeded) {
      _cachedResolutionImageUrl = null;
      _cachedResolutionNote = null;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          succeeded
              ? "Related incident resolved successfully."
              : _cachedResolutionImageUrl != null
              ? "Unable to finish resolving the reports. You can retry without uploading the proof again."
              : "Unable to resolve the related incident. Please try again.",
        ),
        backgroundColor: succeeded ? Colors.green : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Related Reports")),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _groupService.watchGroupMembers(widget.incidentGroupId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const _RelatedReportsMessage(
              icon: Icons.error_outline,
              title: "Unable to load related reports.",
              message: "Please check your connection and try again.",
            );
          }
          final members = (snapshot.data?.docs ?? []).toList()
            ..sort((a, b) {
              if (a.id == widget.primaryReportId) return -1;
              if (b.id == widget.primaryReportId) return 1;
              return _reportTime(b.data()).compareTo(_reportTime(a.data()));
            });

          if (members.isEmpty) {
            return const _RelatedReportsMessage(
              icon: Icons.link_off_outlined,
              title: "No related reports found.",
              message: "This related incident currently has no report members.",
            );
          }

          final pendingCount = members
              .where((member) => member.data()["status"] == "Pending")
              .length;
          final inProgressCount = members
              .where((member) => member.data()["status"] == "In Progress")
              .length;
          final resolvedCount = members
              .where((member) => member.data()["status"] == "Resolved")
              .length;
          final primaryMembers = members
              .where((member) => member.id == widget.primaryReportId)
              .toList(growable: false);
          final hasValidPrimary =
              primaryMembers.length == 1 &&
              primaryMembers.single.data()["primaryReportId"] ==
                  primaryMembers.single.id;
          final knownStatusCount =
              pendingCount + inProgressCount + resolvedCount;
          final hasValidStatusComposition =
              knownStatusCount == members.length &&
              (resolvedCount == 0 || resolvedCount == members.length);
          final hasConsistentMemberMetadata = members.every((member) {
            final data = member.data();
            return data["incidentGroupId"] == widget.incidentGroupId &&
                data["primaryReportId"] == widget.primaryReportId &&
                data["isRemoved"] != true;
          });
          final isConsistent =
              hasValidPrimary &&
              hasValidStatusComposition &&
              hasConsistentMemberMetadata;
          final mayMoveToInProgress =
              isConsistent &&
              pendingCount > 0 &&
              pendingCount + inProgressCount == members.length;
          final mayResolve = isConsistent && inProgressCount == members.length;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.standard),
            children: [
              _GroupStatusSummary(
                totalCount: members.length,
                pendingCount: pendingCount,
                inProgressCount: inProgressCount,
                resolvedCount: resolvedCount,
                isConsistent: isConsistent,
                isOperationRunning: _isGroupOperationRunning,
                onMoveToInProgress: mayMoveToInProgress
                    ? _moveGroupToInProgress
                    : null,
                onResolve: mayResolve ? _resolveRelatedIncident : null,
              ),
              const SizedBox(height: AppSpacing.medium),
              for (final member in members)
                _MemberCard(
                  reportData: member.data(),
                  isPrimary: member.id == widget.primaryReportId,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _GroupStatusSummary extends StatelessWidget {
  const _GroupStatusSummary({
    required this.totalCount,
    required this.pendingCount,
    required this.inProgressCount,
    required this.resolvedCount,
    required this.isConsistent,
    required this.isOperationRunning,
    required this.onMoveToInProgress,
    required this.onResolve,
  });

  final int totalCount;
  final int pendingCount;
  final int inProgressCount;
  final int resolvedCount;
  final bool isConsistent;
  final bool isOperationRunning;
  final VoidCallback? onMoveToInProgress;
  final VoidCallback? onResolve;

  @override
  Widget build(BuildContext context) {
    final summary = resolvedCount == totalCount
        ? "All reports resolved"
        : inProgressCount == totalCount
        ? "All reports In Progress"
        : "$pendingCount Pending • $inProgressCount In Progress";

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "$totalCount Related Reports",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xSmall),
            Text(
              isConsistent
                  ? summary
                  : "Related reports changed. Please reopen and try again.",
              style: TextStyle(
                color: isConsistent ? AppColors.secondaryText : Colors.red,
              ),
            ),
            if (onMoveToInProgress != null || onResolve != null) ...[
              const SizedBox(height: AppSpacing.medium),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: isOperationRunning
                      ? null
                      : onMoveToInProgress ?? onResolve,
                  icon: Icon(
                    onMoveToInProgress != null
                        ? Icons.sync
                        : Icons.check_circle_outline,
                  ),
                  label: Text(
                    onMoveToInProgress != null
                        ? "Move Group to In Progress"
                        : "Resolve Related Incident",
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GroupResolutionProof {
  const _GroupResolutionProof({required this.image, required this.note});

  final File image;
  final String note;
}

class RelatedIncidentSummary extends StatelessWidget {
  const RelatedIncidentSummary({
    super.key,
    required this.incidentGroupId,
    required this.primaryReportId,
  });

  final String incidentGroupId;
  final String primaryReportId;

  @override
  Widget build(BuildContext context) {
    final service = IncidentGroupService();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: service.watchGroupMembers(incidentGroupId),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length;
        final hasLoadError = snapshot.hasError;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.standard),
          decoration: BoxDecoration(
            color: AppColors.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadii.medium),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "RELATED INCIDENT",
                style: TextStyle(
                  color: AppColors.primaryDark,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.small),
              const Text(
                "Related Reports",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.xSmall),
              Text(
                hasLoadError
                    ? "Unable to load related reports."
                    : count == null
                    ? "Loading reports..."
                    : "$count reports",
              ),
              const SizedBox(height: AppSpacing.medium),
              OutlinedButton.icon(
                onPressed: snapshot.hasData && !hasLoadError
                    ? () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminRelatedReportMembersScreen(
                            incidentGroupId: incidentGroupId,
                            primaryReportId: primaryReportId,
                          ),
                        ),
                      )
                    : null,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text("View Related Reports"),
              ),
              const SizedBox(height: AppSpacing.small),
              const Text(
                "This report is part of a related incident. Status changes "
                "will be managed through the related reports.",
                style: TextStyle(color: AppColors.secondaryText),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.reportData,
    required this.selected,
    required this.distanceMeters,
    required this.onTap,
  });

  final Map<String, dynamic> reportData;
  final bool selected;
  final double? distanceMeters;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.medium),
      color: selected ? AppColors.primaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.standard),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 360;
              final image = _ReportThumbnail(
                imageUrl: reportData["imageUrl"]?.toString() ?? "",
                width: compact ? double.infinity : 108,
                height: compact ? 150 : 82,
              );
              final details = _ReportMemberDetails(
                reportData: reportData,
                distanceMeters: distanceMeters,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          selected ? "Selected" : "Select report",
                          style: TextStyle(
                            color: selected
                                ? AppColors.primaryDark
                                : AppColors.secondaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Checkbox(value: selected, onChanged: (_) => onTap()),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.small),
                  if (compact) ...[
                    image,
                    const SizedBox(height: AppSpacing.medium),
                    details,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        image,
                        const SizedBox(width: AppSpacing.medium),
                        Expanded(child: details),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.reportData, required this.isPrimary});

  final Map<String, dynamic> reportData;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.medium),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.standard),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isPrimary) ...[
                  const Chip(
                    avatar: Icon(Icons.star_outline, size: 18),
                    label: Text("PRIMARY REPORT"),
                  ),
                  const SizedBox(height: AppSpacing.small),
                ],
                _ReportThumbnail(
                  imageUrl: reportData["imageUrl"]?.toString() ?? "",
                  width: double.infinity,
                  height: 190,
                ),
                const SizedBox(height: AppSpacing.medium),
                _ReportMemberDetails(reportData: reportData),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportMemberDetails extends StatelessWidget {
  const _ReportMemberDetails({this.reportData = const {}, this.distanceMeters});

  final Map<String, dynamic> reportData;
  final double? distanceMeters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          reportData["category"]?.toString() ?? "Unknown Issue",
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.xSmall),
        Text(
          reportData["purokSubdivision"]?.toString() ?? "Not specified",
          style: const TextStyle(color: AppColors.secondaryText),
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          reportData["description"]?.toString() ?? "No description",
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpacing.small),
        Wrap(
          spacing: AppSpacing.small,
          runSpacing: AppSpacing.xSmall,
          children: [
            Text(
              reportData["status"]?.toString() ?? "Pending",
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              _formatReportTime(reportData["createdAt"]),
              style: const TextStyle(color: AppColors.secondaryText),
            ),
            if (distanceMeters != null)
              Text(
                _formatDistance(distanceMeters!),
                style: const TextStyle(color: AppColors.secondaryText),
              ),
          ],
        ),
      ],
    );
  }
}

class _ReportThumbnail extends StatelessWidget {
  const _ReportThumbnail({
    required this.imageUrl,
    required this.width,
    required this.height,
  });

  final String imageUrl;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: width,
      height: height,
      color: AppColors.subtleSurface,
      alignment: Alignment.center,
      child: const Icon(
        Icons.broken_image_outlined,
        color: AppColors.secondaryText,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.medium),
      child: imageUrl.trim().isEmpty
          ? placeholder
          : Semantics(
              button: true,
              label: 'Open incident photo full screen',
              child: GestureDetector(
                onTap: () => FullScreenReportImage.open(context, imageUrl),
                child: Image.network(
                  imageUrl,
                  width: width,
                  height: height,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : Container(
                          width: width,
                          height: height,
                          color: AppColors.subtleSurface,
                          alignment: Alignment.center,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2.2,
                          ),
                        ),
                  errorBuilder: (context, error, stackTrace) => placeholder,
                ),
              ),
            ),
    );
  }
}

class _RelatedReportsMessage extends StatelessWidget {
  const _RelatedReportsMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: AppColors.secondaryText),
            const SizedBox(height: AppSpacing.medium),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }
}

DateTime _reportTime(Map<String, dynamic> data) {
  final value = data["createdAt"];
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return DateTime.fromMillisecondsSinceEpoch(0);
}

String _formatReportTime(Object? value) {
  final date = value is Timestamp
      ? value.toDate().toLocal()
      : value is DateTime
      ? value.toLocal()
      : null;
  if (date == null) return "Time unavailable";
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
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, "0");
  final period = date.hour < 12 ? "AM" : "PM";
  return "${months[date.month - 1]} ${date.day}, ${date.year} • "
      "$hour:$minute $period";
}

double _haversineDistance(
  double latitudeA,
  double longitudeA,
  double latitudeB,
  double longitudeB,
) {
  const earthRadiusMeters = 6371000.0;
  double radians(double degrees) => degrees * math.pi / 180;
  final latitudeDelta = radians(latitudeB - latitudeA);
  final longitudeDelta = radians(longitudeB - longitudeA);
  final value =
      math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
      math.cos(radians(latitudeA)) *
          math.cos(radians(latitudeB)) *
          math.sin(longitudeDelta / 2) *
          math.sin(longitudeDelta / 2);
  return earthRadiusMeters *
      2 *
      math.atan2(math.sqrt(value), math.sqrt(1 - value));
}

String _formatDistance(double meters) {
  if (meters < 1000) return "${meters.round()} m away";
  return "${(meters / 1000).toStringAsFixed(1)} km away";
}
