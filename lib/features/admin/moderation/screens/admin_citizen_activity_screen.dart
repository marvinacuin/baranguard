import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/services/connectivity_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../reports/widgets/full_screen_report_image.dart';
import '../../../reports/widgets/report_status_timeline.dart';
import '../../../reports/widgets/resolution_proof_section.dart';
import '../../presentation/screens/admin_map_screen.dart';
import '../models/citizen_moderation_model.dart';
import '../services/citizen_moderation_service.dart';
import '../widgets/suspension_expiration_refresh.dart';

class AdminCitizenActivityScreen extends StatefulWidget {
  const AdminCitizenActivityScreen({
    required this.citizenUid,
    required this.displayId,
    required this.reports,
    required this.moderation,
    super.key,
  });

  final String citizenUid;
  final String displayId;
  final List<AdminCitizenReport> reports;
  final CitizenModerationModel? moderation;

  @override
  State<AdminCitizenActivityScreen> createState() =>
      _AdminCitizenActivityScreenState();
}

class _AdminCitizenActivityScreenState
    extends State<AdminCitizenActivityScreen> {
  final CitizenModerationService _service = CitizenModerationService();
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  late final Stream<ServerSnapshot<CitizenModerationModel?>> _moderationStream;
  bool _isSubmitting = false;
  bool _isHandlingBack = false;
  int _availabilityRevision = 0;
  bool _hasShownServerData = false;
  _ServerAvailability _availability = _ServerAvailability.checking;

  static const _offlineMessage =
      'No internet connection. Please connect to the internet and try again.';

  @override
  void initState() {
    super.initState();
    _moderationStream = _service.watchModerationState(widget.citizenUid);
    _connectivityService.addListener(_onConnectivityChanged);
    _confirmServerAvailability();
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_onConnectivityChanged);
    super.dispose();
  }

  void _onConnectivityChanged() {
    if (!mounted) return;
    final status = _connectivityService.status;
    if (status == NetworkStatus.offline) {
      _availabilityRevision++;
      setState(() => _availability = _ServerAvailability.offline);
    } else if (status == NetworkStatus.online) {
      _confirmServerAvailability();
    } else {
      _availabilityRevision++;
      setState(() => _availability = _ServerAvailability.checking);
    }
  }

  Future<void> _confirmServerAvailability() async {
    final revision = ++_availabilityRevision;
    if (mounted) {
      setState(() => _availability = _ServerAvailability.checking);
    }

    if (_connectivityService.status == NetworkStatus.offline) {
      if (mounted && revision == _availabilityRevision) {
        setState(() => _availability = _ServerAvailability.offline);
      }
      return;
    }

    try {
      await _service.verifyServerAvailability();
      if (!mounted || revision != _availabilityRevision) return;
      setState(() {
        _availability = _ServerAvailability.online;
        _hasShownServerData = false;
      });
    } on FirebaseException catch (error) {
      if (!mounted || revision != _availabilityRevision) return;
      setState(
        () => _availability =
            error.code == 'unavailable' ||
                error.code == 'network-request-failed'
            ? _ServerAvailability.offline
            : _ServerAvailability.error,
      );
    } catch (_) {
      if (!mounted || revision != _availabilityRevision) return;
      setState(() => _availability = _ServerAvailability.error);
    }
  }

  Future<void> _retry() async {
    await _connectivityService.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePop,
      child: _buildCurrentState(),
    );
  }

  void _handlePop(bool didPop, Object? result) {
    if (didPop || _isHandlingBack || !mounted) return;
    _isHandlingBack = true;
    Navigator.of(context).pop(result);
  }

  Widget _buildCurrentState() {
    if (_availability == _ServerAvailability.checking) {
      return _availabilityScreen(
        const Center(child: CircularProgressIndicator()),
      );
    }
    if (_availability == _ServerAvailability.offline) {
      return _availabilityScreen(_offlineState());
    }
    if (_availability == _ServerAvailability.error) {
      return _availabilityScreen(_errorState());
    }

    return StreamBuilder<ServerSnapshot<CitizenModerationModel?>>(
      stream: _moderationStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _availabilityScreen(_errorState());
        }
        if (!snapshot.hasData) {
          return _availabilityScreen(
            const Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data!.isFromCache) {
          return _availabilityScreen(
            _hasShownServerData
                ? _offlineState()
                : const Center(child: CircularProgressIndicator()),
          );
        }
        _hasShownServerData = true;
        final moderation = snapshot.data!.data;
        return SuspensionExpirationRefresh(
          moderations: [?moderation],
          builder: (_) => _buildScreen(moderation),
        );
      },
    );
  }

  Widget _availabilityScreen(Widget body) => Scaffold(
    appBar: AppBar(title: const Text('Citizen Activity')),
    body: SafeArea(child: body),
  );

  Widget _offlineState() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off, size: 52, color: AppColors.secondaryText),
          const SizedBox(height: AppSpacing.medium),
          const Text(_offlineMessage, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.standard),
          ElevatedButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );

  Widget _errorState() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 52, color: AppColors.error),
          const SizedBox(height: AppSpacing.medium),
          const Text(
            'Unable to refresh moderation status. Please try again.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.standard),
          ElevatedButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );

  Widget _buildScreen(CitizenModerationModel? moderation) {
    final sortedReports = [...widget.reports]
      ..sort((a, b) => b.activityTime.compareTo(a.activityTime));
    final now = DateTime.now();
    final suspended = moderation?.isSuspendedAt(now) ?? false;
    final pending = _countStatus('Pending');
    final inProgress = _countStatus('In Progress');
    final resolved = _countStatus('Resolved');
    final removed = widget.reports.where((report) => report.isRemoved).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Citizen Activity')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.standard,
            AppSpacing.standard,
            AppSpacing.standard,
            AppSpacing.large,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SummaryCard(
                      displayId: widget.displayId,
                      suspended: suspended,
                      suspensionCount: moderation?.suspensionCount ?? 0,
                      naturalEnd: suspended ? moderation?.naturalEnd : null,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    Wrap(
                      spacing: AppSpacing.small,
                      runSpacing: AppSpacing.small,
                      children: [
                        _MetricCard(
                          label: 'Total',
                          value: widget.reports.length,
                        ),
                        _MetricCard(label: 'Pending', value: pending),
                        _MetricCard(label: 'In Progress', value: inProgress),
                        _MetricCard(label: 'Resolved', value: resolved),
                        _MetricCard(label: 'Removed', value: removed),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.large),
                    _ModerationActionsCard(
                      suspended: suspended,
                      suspensionCount: moderation?.suspensionCount ?? 0,
                      naturalEnd: suspended ? moderation?.naturalEnd : null,
                      isSubmitting: _isSubmitting,
                      onSuspend: suspended
                          ? null
                          : () => _requestSuspension(moderation),
                      onLift: suspended ? _requestLift : null,
                    ),
                    const SizedBox(height: AppSpacing.large),
                    Text(
                      'Report Activity',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    if (sortedReports.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(AppSpacing.large),
                          child: Text(
                            'No report activity yet.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    else
                      ...sortedReports.map(
                        (report) => _ReportActivityCard(
                          report: report,
                          onTap: () => _showReportDetails(report),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _countStatus(String status) => widget.reports
      .where((report) => !report.isRemoved && report.status == status)
      .length;

  Future<void> _showReportDetails(AdminCitizenReport report) {
    final data = report.data;
    final imageUrl = data['imageUrl']?.toString().trim() ?? '';
    final category = data['category']?.toString() ?? 'Unknown Issue';
    final status = report.isRemoved ? 'Removed' : report.status;
    final purokSubdivision =
        data['purokSubdivision']?.toString() ?? 'Not specified';
    final description = data['description']?.toString() ?? 'No description';
    final rawLatitude = data['latitude'];
    final rawLongitude = data['longitude'];
    final latitude = rawLatitude is num ? rawLatitude.toDouble() : null;
    final longitude = rawLongitude is num ? rawLongitude.toDouble() : null;
    final hasValidCoordinates =
        latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Report Details'),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (imageUrl.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.medium),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Semantics(
                        button: true,
                        label: 'Open incident photo full screen',
                        child: GestureDetector(
                          onTap: () => FullScreenReportImage.open(
                            dialogContext,
                            imageUrl,
                          ),
                          child: Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, progress) =>
                                progress == null
                                ? child
                                : Container(
                                    color: AppColors.subtleSurface,
                                    alignment: Alignment.center,
                                    child: const CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                    ),
                                  ),
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                                  color: AppColors.subtleSurface,
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                    size: 44,
                                    color: AppColors.secondaryText,
                                  ),
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.standard),
                ],
                _ReportDetailField(label: 'Category', value: category),
                _ReportDetailField(label: 'Status', value: status),
                _ReportDetailField(
                  label: 'Purok / Subdivision',
                  value: purokSubdivision,
                ),
                _ReportDetailField(
                  label: 'Reported on',
                  value: _formatReportCreatedAt(data['createdAt']),
                ),
                _ReportDetailField(label: 'Description', value: description),
                const Divider(color: AppColors.border),
                const SizedBox(height: AppSpacing.small),
                ReportStatusTimeline(reportData: data),
                ResolutionProofSection(reportData: data),
              ],
            ),
          ),
        ),
        actions: [
          if (hasValidCoordinates)
            TextButton.icon(
              onPressed: () {
                Navigator.push(
                  dialogContext,
                  MaterialPageRoute(
                    builder: (_) => AdminMapScreen(
                      latitude: latitude,
                      longitude: longitude,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.map_outlined),
              label: const Text('View on Map'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _requestSuspension(CitizenModerationModel? moderation) async {
    if (_isSubmitting || _availability != _ServerAvailability.online) return;
    final nextCount = (moderation?.suspensionCount ?? 0) + 1;
    final request = await _showSuspensionDialog(nextCount);
    if (request == null || !mounted) return;
    if (_availability != _ServerAvailability.online) {
      _showOfflineMessage();
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _service.suspendReporting(
        citizenUid: widget.citizenUid,
        reason: request.reason,
        explanation: request.explanation,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reporting has been temporarily suspended for ${CitizenModerationService.durationDaysForCount(nextCount)} day${CitizenModerationService.durationDaysForCount(nextCount) == 1 ? '' : 's'}.',
          ),
          backgroundColor: AppColors.resolved,
        ),
      );
    } catch (error) {
      if (mounted) _showModerationError(error);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _requestLift() async {
    if (_isSubmitting || _availability != _ServerAvailability.online) return;
    final reason = await _showLiftDialog();
    if (reason == null || !mounted) return;
    if (_availability != _ServerAvailability.online) {
      _showOfflineMessage();
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _service.liftSuspension(
        citizenUid: widget.citizenUid,
        liftReason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reporting suspension has been lifted.'),
          backgroundColor: AppColors.resolved,
        ),
      );
    } catch (error) {
      if (mounted) _showModerationError(error);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showOfflineMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(_offlineMessage),
        backgroundColor: AppColors.error,
      ),
    );
  }

  void _showModerationError(Object error) {
    final message = switch (error) {
      ModerationAuthenticationException() =>
        'Your Admin session is no longer available. Please sign in again.',
      ModerationValidationException() =>
        'Please provide a valid reason and try again.',
      ModerationStateChangedException() =>
        'The moderation status changed. Please review the current status and try again.',
      FirebaseException(code: 'permission-denied') =>
        'This action was not permitted. The moderation status may have changed.',
      FirebaseException(code: 'unavailable') =>
        'Unable to connect right now. Please check your connection and try again.',
      _ => 'Unable to complete the moderation action. Please try again.',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  Future<_SuspensionRequest?> _showSuspensionDialog(int nextCount) async {
    String? selectedReason;
    var explanationText = '';
    final duration = CitizenModerationService.durationDaysForCount(nextCount);

    final result = await showModalBottomSheet<_SuspensionRequest>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final explanation = explanationText.trim();
          final valid =
              selectedReason != null &&
              explanationText.length <= 500 &&
              (selectedReason != 'Other' || explanation.isNotEmpty);

          return Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.standard,
              AppSpacing.standard,
              AppSpacing.standard,
              MediaQuery.viewInsetsOf(context).bottom + AppSpacing.standard,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Temporarily Suspend Reporting',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Text(widget.displayId),
                  Text('Next suspension: #$nextCount'),
                  Text('Duration: $duration day${duration == 1 ? '' : 's'}'),
                  const SizedBox(height: AppSpacing.standard),
                  FormField<String>(
                    key: ValueKey(selectedReason),
                    initialValue: selectedReason,
                    builder: (field) => InkWell(
                      onTap: () async {
                        final selection = await _showSuspensionReasonSelector(
                          selectedReason,
                        );
                        if (selection == null) return;
                        field.didChange(selection);
                        setSheetState(() => selectedReason = selection);
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Reason',
                          prefixIcon: Icon(Icons.policy_outlined),
                          suffixIcon: Icon(Icons.arrow_drop_down),
                        ),
                        child: Text(
                          selectedReason ?? 'Select Reason',
                          maxLines: 2,
                          softWrap: true,
                          style: selectedReason == null
                              ? const TextStyle(color: AppColors.secondaryText)
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  TextField(
                    maxLength: 500,
                    maxLines: 3,
                    onChanged: (value) =>
                        setSheetState(() => explanationText = value),
                    decoration: InputDecoration(
                      labelText: selectedReason == 'Other'
                          ? 'Explanation'
                          : 'Explanation (Optional)',
                      hintText:
                          'Enter additional details about the suspension...',
                      helperText: selectedReason == 'Other'
                          ? 'Required when the reason is Other.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  const Text(
                    'This temporarily prevents the citizen from submitting new reports. They can still use other BARANGUARD features.',
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.medium),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: valid
                              ? () => Navigator.pop(
                                  sheetContext,
                                  _SuspensionRequest(
                                    reason: selectedReason!,
                                    explanation: explanation,
                                  ),
                                )
                              : null,
                          child: const Text('Confirm Suspension'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    return result;
  }

  Future<String?> _showSuspensionReasonSelector(String? selectedReason) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.large),
        ),
      ),
      builder: (selectorContext) => FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.standard,
                0,
                AppSpacing.standard,
                AppSpacing.medium,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Select Reason',
                  style: Theme.of(selectorContext).textTheme.titleLarge,
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: CitizenModerationService.suspensionReasons.length,
                itemBuilder: (context, index) {
                  final reason =
                      CitizenModerationService.suspensionReasons[index];
                  final selected = reason == selectedReason;
                  return Container(
                    color: selected
                        ? AppColors.primaryContainer
                        : Colors.transparent,
                    child: ListTile(
                      minVerticalPadding: AppSpacing.medium,
                      title: Text(
                        reason,
                        softWrap: true,
                        style: TextStyle(
                          color: selected
                              ? AppColors.primaryDark
                              : AppColors.primaryText,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(
                              Icons.check_circle,
                              color: AppColors.primary,
                            )
                          : null,
                      onTap: () => Navigator.pop(selectorContext, reason),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _showLiftDialog() async {
    var liftReason = '';
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final reason = liftReason.trim();
          final valid = reason.isNotEmpty && liftReason.length <= 500;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.standard,
              AppSpacing.standard,
              AppSpacing.standard,
              MediaQuery.viewInsetsOf(context).bottom + AppSpacing.standard,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Lift Suspension',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Text(widget.displayId),
                  const SizedBox(height: AppSpacing.medium),
                  TextField(
                    maxLength: 500,
                    maxLines: 3,
                    autofocus: true,
                    onChanged: (value) =>
                        setSheetState(() => liftReason = value),
                    decoration: const InputDecoration(
                      labelText: 'Reason for lifting suspension',
                    ),
                  ),
                  const Text(
                    'Reporting access will be restored immediately. The suspension count will not be reduced.',
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.medium),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: valid
                              ? () => Navigator.pop(sheetContext, reason)
                              : null,
                          child: const Text('Confirm Lift'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    return result;
  }
}

enum _ServerAvailability { checking, online, offline, error }

class _SuspensionRequest {
  const _SuspensionRequest({required this.reason, required this.explanation});

  final String reason;
  final String explanation;
}

class _ModerationActionsCard extends StatelessWidget {
  const _ModerationActionsCard({
    required this.suspended,
    required this.suspensionCount,
    required this.naturalEnd,
    required this.isSubmitting,
    required this.onSuspend,
    required this.onLift,
  });

  final bool suspended;
  final int suspensionCount;
  final DateTime? naturalEnd;
  final bool isSubmitting;
  final VoidCallback? onSuspend;
  final VoidCallback? onLift;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.standard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Moderation', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.small),
            if (suspended) ...[
              Text('Temporarily Suspended — Suspension #$suspensionCount'),
              if (naturalEnd != null)
                Text(
                  'Ends ${_formatDateTime(naturalEnd!)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: AppSpacing.standard),
              OutlinedButton.icon(
                onPressed: isSubmitting ? null : onLift,
                icon: isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_open_outlined),
                label: Text(isSubmitting ? 'Processing...' : 'Lift Suspension'),
              ),
            ] else ...[
              const Text('Reporting is currently active for this citizen.'),
              const SizedBox(height: AppSpacing.standard),
              ElevatedButton.icon(
                onPressed: isSubmitting ? null : onSuspend,
                icon: isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.block_outlined),
                label: Text(
                  isSubmitting
                      ? 'Processing...'
                      : 'Temporarily Suspend Reporting',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.displayId,
    required this.suspended,
    required this.suspensionCount,
    required this.naturalEnd,
  });

  final String displayId;
  final bool suspended;
  final int suspensionCount;
  final DateTime? naturalEnd;

  @override
  Widget build(BuildContext context) {
    final color = suspended ? AppColors.error : AppColors.resolved;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.primaryContainer,
              child: Icon(
                Icons.person_outline,
                size: 31,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            Text(
              displayId,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.medium),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.medium,
                vertical: AppSpacing.small,
              ),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Text(
                suspended ? 'Temporarily Suspended' : 'Active',
                style: TextStyle(
                  color: AppColors.statusText(color),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (naturalEnd != null) ...[
              const SizedBox(height: AppSpacing.small),
              Text(
                'Suspension ends ${_formatDateTime(naturalEnd!)}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.small),
            Text('Suspension Count: $suspensionCount'),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 104),
      padding: const EdgeInsets.all(AppSpacing.medium),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Column(
        children: [
          Text('$value', style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ReportActivityCard extends StatelessWidget {
  const _ReportActivityCard({required this.report, required this.onTap});

  final AdminCitizenReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = report.data['category']?.toString() ?? 'Unknown Issue';
    final description =
        report.data['description']?.toString() ?? 'No description';
    final color = report.isRemoved
        ? AppColors.error
        : switch (report.status) {
            'Resolved' => AppColors.resolved,
            'In Progress' => AppColors.inProgress,
            _ => AppColors.pending,
          };

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.medium),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.standard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      category,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.small),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.medium,
                      vertical: AppSpacing.xSmall,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      report.isRemoved ? 'Removed' : report.status,
                      style: TextStyle(
                        color: AppColors.statusText(color),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xSmall),
                  const Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: AppColors.secondaryText,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.small),
              Text(description, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: AppSpacing.small),
              Text(
                _formatDateTime(report.createdAt),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.secondaryText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportDetailField extends StatelessWidget {
  const _ReportDetailField({required this.label, required this.value});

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
          const SizedBox(height: AppSpacing.xSmall),
          Text(value),
        ],
      ),
    );
  }
}

String _formatReportCreatedAt(Object? value) {
  if (value is Timestamp) return _formatDateTime(value.toDate());
  if (value is DateTime) return _formatDateTime(value);
  return 'Not available';
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour == 0
      ? 12
      : local.hour > 12
      ? local.hour - 12
      : local.hour;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour >= 12 ? 'PM' : 'AM';
  return '$month/$day/${local.year} $hour:$minute $period';
}
