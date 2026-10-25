import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/services/connectivity_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../models/citizen_moderation_model.dart';
import '../services/citizen_moderation_service.dart';
import '../widgets/suspension_expiration_refresh.dart';
import 'admin_citizen_activity_screen.dart';

class AdminUserManagementScreen extends StatefulWidget {
  const AdminUserManagementScreen({super.key});

  @override
  State<AdminUserManagementScreen> createState() =>
      _AdminUserManagementScreenState();
}

class _AdminUserManagementScreenState extends State<AdminUserManagementScreen> {
  final CitizenModerationService _service = CitizenModerationService();
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  final TextEditingController _searchController = TextEditingController();
  late Stream<ServerSnapshot<List<AdminCitizenReport>>> _reportActivityStream;
  late Stream<ServerSnapshot<Map<String, CitizenModerationModel>>>
  _moderationStatesStream;
  int _streamRevision = 0;
  int _availabilityRevision = 0;
  bool _isHandlingBack = false;
  bool _hasShownServerData = false;
  _ServerAvailability _availability = _ServerAvailability.checking;

  static const _offlineMessage =
      'No internet connection. Please connect to the internet and try again.';

  @override
  void initState() {
    super.initState();
    _initializeStreams();
    _connectivityService.addListener(_onConnectivityChanged);
    _confirmServerAvailability();
  }

  void _initializeStreams() {
    _reportActivityStream = _service.watchReportActivity();
    _moderationStatesStream = _service.watchModerationStates();
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_onConnectivityChanged);
    _searchController.dispose();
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
        _streamRevision++;
        _initializeStreams();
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
      child: Scaffold(
        appBar: AppBar(title: const Text('User Management')),
        body: SafeArea(
          child: _availability == _ServerAvailability.checking
              ? const Center(child: CircularProgressIndicator())
              : _availability == _ServerAvailability.offline
              ? _offlineState()
              : _availability == _ServerAvailability.error
              ? _errorState()
              : StreamBuilder<ServerSnapshot<List<AdminCitizenReport>>>(
                  key: ValueKey('reports-$_streamRevision'),
                  stream: _reportActivityStream,
                  builder: (context, reportSnapshot) {
                    if (reportSnapshot.hasError) return _errorState();
                    if (!reportSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (reportSnapshot.data!.isFromCache) {
                      return _hasShownServerData
                          ? _offlineState()
                          : const Center(child: CircularProgressIndicator());
                    }

                    return StreamBuilder<
                      ServerSnapshot<Map<String, CitizenModerationModel>>
                    >(
                      key: ValueKey('moderation-$_streamRevision'),
                      stream: _moderationStatesStream,
                      builder: (context, moderationSnapshot) {
                        if (moderationSnapshot.hasError) return _errorState();
                        if (!moderationSnapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (moderationSnapshot.data!.isFromCache) {
                          return _hasShownServerData
                              ? _offlineState()
                              : const Center(
                                  child: CircularProgressIndicator(),
                                );
                        }

                        _hasShownServerData = true;
                        return SuspensionExpirationRefresh(
                          moderations: moderationSnapshot.data!.data.values,
                          builder: (_) => _buildContent(
                            reportSnapshot.data!.data,
                            moderationSnapshot.data!.data,
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }

  void _handlePop(bool didPop, Object? result) {
    if (didPop || _isHandlingBack || !mounted) return;
    _isHandlingBack = true;
    Navigator.of(context).pop(result);
  }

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

  Widget _buildContent(
    List<AdminCitizenReport> reports,
    Map<String, CitizenModerationModel> moderationStates,
  ) {
    final grouped = <String, List<AdminCitizenReport>>{};
    for (final report in reports) {
      grouped.putIfAbsent(report.citizenUid, () => []).add(report);
    }

    final now = DateTime.now();
    final entries = grouped.entries
        .map(
          (entry) => _CitizenActivitySummary(
            citizenUid: entry.key,
            reports: entry.value,
            moderation: moderationStates[entry.key],
          ),
        )
        .toList();

    entries.sort((a, b) {
      final suspendedComparison = (b.isSuspendedAt(now) ? 1 : 0).compareTo(
        a.isSuspendedAt(now) ? 1 : 0,
      );
      if (suspendedComparison != 0) return suspendedComparison;
      return b.latestActivity.compareTo(a.latestActivity);
    });

    final search = _searchController.text.trim().toUpperCase();
    final filtered = entries
        .where((entry) => entry.displayId.toUpperCase().contains(search))
        .toList(growable: false);

    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.standard,
              AppSpacing.standard,
              AppSpacing.standard,
              AppSpacing.small,
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Search anonymous Citizen ID',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
          ),
        ),
      ],
      body: entries.isEmpty
          ? _emptyState('No citizen report activity yet.')
          : filtered.isEmpty
          ? _emptyState('No matching Citizen activity found.')
          : RefreshIndicator(
              onRefresh: () async => _retry(),
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.standard,
                  AppSpacing.small,
                  AppSpacing.standard,
                  AppSpacing.large,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, index) => _CitizenCard(
                  summary: filtered[index],
                  now: now,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AdminCitizenActivityScreen(
                          citizenUid: filtered[index].citizenUid,
                          displayId: filtered[index].displayId,
                          reports: filtered[index].reports,
                          moderation: filtered[index].moderation,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
    );
  }

  Widget _errorState() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 52, color: AppColors.error),
          const SizedBox(height: AppSpacing.medium),
          const Text(
            'Unable to load citizen report activity.',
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

  Widget _emptyState(String message) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.people_outline,
            size: 54,
            color: AppColors.secondaryText,
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

enum _ServerAvailability { checking, online, offline, error }

class _CitizenActivitySummary {
  _CitizenActivitySummary({
    required this.citizenUid,
    required this.reports,
    required this.moderation,
  }) {
    reports.sort((a, b) => b.activityTime.compareTo(a.activityTime));
  }

  final String citizenUid;
  final List<AdminCitizenReport> reports;
  final CitizenModerationModel? moderation;

  String get displayId =>
      CitizenModerationService.anonymousDisplayId(citizenUid);
  DateTime get latestActivity => reports.first.activityTime;
  int get total => reports.length;
  int get removed => reports.where((report) => report.isRemoved).length;
  int countStatus(String status) => reports
      .where((report) => !report.isRemoved && report.status == status)
      .length;
  bool isSuspendedAt(DateTime now) => moderation?.isSuspendedAt(now) ?? false;
}

class _CitizenCard extends StatelessWidget {
  const _CitizenCard({
    required this.summary,
    required this.now,
    required this.onTap,
  });

  final _CitizenActivitySummary summary;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final suspended = summary.isSuspendedAt(now);
    final statusColor = suspended ? AppColors.error : AppColors.resolved;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Card(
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
                      const CircleAvatar(
                        backgroundColor: AppColors.primaryContainer,
                        child: Icon(
                          Icons.person_outline,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.medium),
                      Expanded(
                        child: Text(
                          summary.displayId,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Wrap(
                    spacing: AppSpacing.small,
                    runSpacing: AppSpacing.small,
                    children: [
                      _CountChip(label: 'Total', value: summary.total),
                      _CountChip(
                        label: 'Pending',
                        value: summary.countStatus('Pending'),
                      ),
                      _CountChip(
                        label: 'In Progress',
                        value: summary.countStatus('In Progress'),
                      ),
                      _CountChip(
                        label: 'Resolved',
                        value: summary.countStatus('Resolved'),
                      ),
                      _CountChip(label: 'Removed', value: summary.removed),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        suspended
                            ? Icons.block_outlined
                            : Icons.check_circle_outline,
                        size: 20,
                        color: statusColor,
                      ),
                      const SizedBox(width: AppSpacing.small),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              suspended ? 'Temporarily Suspended' : 'Active',
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (suspended && summary.moderation != null)
                              Text(
                                'Until ${_formatDateTime(summary.moderation!.naturalEnd)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            Text(
                              'Suspension Count: ${summary.moderation?.suspensionCount ?? 0}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.medium,
        vertical: AppSpacing.small,
      ),
      decoration: BoxDecoration(
        color: AppColors.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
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
