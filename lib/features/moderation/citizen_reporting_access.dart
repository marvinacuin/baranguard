import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class CitizenReportingModeration {
  const CitizenReportingModeration({
    required this.suspensionCount,
    required this.suspensionStartedAt,
    required this.reason,
    required this.explanation,
    required this.liftedAt,
  });

  final int suspensionCount;
  final DateTime suspensionStartedAt;
  final String reason;
  final String explanation;
  final DateTime? liftedAt;

  factory CitizenReportingModeration.fromMap(Map<String, dynamic> data) {
    final startedAt = data['suspensionStartedAt'];
    final liftedAt = data['liftedAt'];
    return CitizenReportingModeration(
      suspensionCount: (data['suspensionCount'] as num?)?.toInt() ?? 0,
      suspensionStartedAt: startedAt is Timestamp
          ? startedAt.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      reason: data['suspensionReason']?.toString() ?? '',
      explanation: data['suspensionExplanation']?.toString() ?? '',
      liftedAt: liftedAt is Timestamp ? liftedAt.toDate() : null,
    );
  }

  int get durationDays {
    if (suspensionCount == 1) return 1;
    if (suspensionCount == 2) return 7;
    if (suspensionCount == 3) return 30;
    return 60;
  }

  DateTime get naturalEnd =>
      suspensionStartedAt.add(Duration(days: durationDays));

  bool isActiveAt(DateTime now) => liftedAt == null && now.isBefore(naturalEnd);
}

class CitizenReportingAccessService {
  CitizenReportingAccessService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  /// Informational only. Reporting restoration remains time/rules based.
  Future<void> ensureExpirationNotification({
    required String expectedUid,
  }) async {
    if (_auth.currentUser?.uid != expectedUid) return;
    final moderation = _firestore
        .collection('citizenModeration')
        .doc(expectedUid);
    await _firestore.runTransaction((transaction) async {
      if (_auth.currentUser?.uid != expectedUid) return;
      final snapshot = await transaction.get(moderation);
      final data = snapshot.data();
      if (!snapshot.exists ||
          data == null ||
          !data.containsKey('liftedAt') ||
          data['liftedAt'] != null ||
          data['suspensionCount'] is! int ||
          (data['suspensionCount'] as int) < 1 ||
          data['suspensionStartedAt'] is! Timestamp ||
          data['updatedAt'] is! Timestamp ||
          data['suspensionReason'] is! String ||
          data['suspensionExplanation'] is! String) {
        return;
      }
      final reason = data['suspensionReason'] as String;
      final explanation = data['suspensionExplanation'] as String;
      const reasons = {
        'Repeated False / Invalid Reports',
        'Repeated Inappropriate Content',
        'Spam / Abuse of Reporting System',
        'Repeated Test / Accidental Reports',
        'Misuse of Reporting Feature',
        'Repeated Reports Outside Barangay Sto. Tomas',
        'Other',
      };
      if (data.length != 6 ||
          !reasons.contains(reason) ||
          explanation.length > 500 ||
          (reason == 'Other' && explanation.trim().isEmpty)) {
        return;
      }
      final state = CitizenReportingModeration.fromMap(data);
      if (state.isActiveAt(DateTime.now())) return;
      final id =
          'reportingSuspensionExpired_${expectedUid}_${state.suspensionCount}';
      final notification = _firestore.collection('notifications').doc(id);
      final existing = await transaction.get(notification);
      if (existing.exists || _auth.currentUser?.uid != expectedUid) return;
      transaction.set(notification, {
        'notificationId': id,
        'userId': expectedUid,
        'type': 'reportingSuspensionExpired',
        'title': 'Reporting Access Restored',
        'message':
            'Your temporary reporting suspension has ended. You can now submit reports again.',
        'suspensionNumber': state.suspensionCount,
        'suspensionStartedAt': data['suspensionStartedAt'],
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });
    });
  }

  DocumentReference<Map<String, dynamic>>? get _currentReference {
    final user = _auth.currentUser;
    return user == null
        ? null
        : _firestore.collection('citizenModeration').doc(user.uid);
  }

  Future<CitizenReportingModeration?> getCurrentState() async {
    final reference = _currentReference;
    if (reference == null) return null;
    final snapshot = await reference.get();
    final data = snapshot.data();
    return snapshot.exists && data != null
        ? CitizenReportingModeration.fromMap(data)
        : null;
  }

  Stream<CitizenReportingModeration?> watchCurrentState() {
    final reference = _currentReference;
    if (reference == null) return Stream.value(null);
    return reference.snapshots().map((snapshot) {
      final data = snapshot.data();
      return snapshot.exists && data != null
          ? CitizenReportingModeration.fromMap(data)
          : null;
    });
  }
}

/// Coalesces startup/resume checks; durable deduplication lives in Firestore.
class SuspensionExpirationCheckCoordinator {
  SuspensionExpirationCheckCoordinator(this.service, {this.now = DateTime.now});
  final CitizenReportingAccessService service;
  final DateTime Function() now;
  String? _uid;
  DateTime? _lastAttempt;
  bool _running = false;
  bool _disposed = false;

  Future<void> check(String? uid) async {
    if (_disposed) return;
    if (_uid != uid) {
      _uid = uid;
      _lastAttempt = null;
    }
    if (uid == null || _running) return;
    final last = _lastAttempt;
    if (last != null &&
        !now().isBefore(last) &&
        now().difference(last) < const Duration(seconds: 10)) {
      return;
    }
    _lastAttempt = now();
    _running = true;
    try {
      await service.ensureExpirationNotification(expectedUid: uid);
    } catch (error) {
      debugPrint('Suspension expiration notification check failed: $error');
    } finally {
      _running = false;
      final current = _uid;
      if (!_disposed && current != null && current != uid) {
        unawaited(check(current));
      }
    }
  }

  void dispose() {
    _disposed = true;
    _uid = null;
    _lastAttempt = null;
  }
}

String formatModerationDateTime(DateTime value) {
  final local = value.toLocal();
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '${months[local.month - 1]} ${local.day}, ${local.year} • '
      '$hour:$minute $period';
}

Future<void> showReportingSuspendedDialog(
  BuildContext context,
  CitizenReportingModeration moderation,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Reporting Temporarily Suspended'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Reason', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(moderation.reason),
            if (moderation.explanation.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Explanation',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(moderation.explanation),
            ],
            const SizedBox(height: 16),
            const Text(
              'You can submit reports again',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(formatModerationDateTime(moderation.naturalEnd)),
            const SizedBox(height: 16),
            const Text(
              'You can continue using other BARANGUARD features while '
              'reporting is temporarily suspended.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

typedef ReportingAccessBuilder =
    Widget Function(BuildContext context, bool suspended, VoidCallback onTap);

class ReportingAccessGate extends StatefulWidget {
  const ReportingAccessGate({
    required this.onAllowed,
    required this.builder,
    super.key,
  });

  final VoidCallback onAllowed;
  final ReportingAccessBuilder builder;

  @override
  State<ReportingAccessGate> createState() => _ReportingAccessGateState();
}

class _ReportingAccessGateState extends State<ReportingAccessGate> {
  final CitizenReportingAccessService _service =
      CitizenReportingAccessService();
  StreamSubscription<CitizenReportingModeration?>? _subscription;
  Timer? _expirationTimer;
  CitizenReportingModeration? _moderation;

  @override
  void initState() {
    super.initState();
    _subscription = _service.watchCurrentState().listen(_handleState);
  }

  void _handleState(CitizenReportingModeration? moderation) {
    _expirationTimer?.cancel();
    if (!mounted) return;
    setState(() => _moderation = moderation);

    if (moderation?.isActiveAt(DateTime.now()) == true) {
      final remaining = moderation!.naturalEnd.difference(DateTime.now());
      _expirationTimer = Timer(remaining, () {
        if (mounted) setState(() {});
      });
    }
  }

  void _handleTap() {
    final moderation = _moderation;
    if (moderation?.isActiveAt(DateTime.now()) == true) {
      showReportingSuspendedDialog(context, moderation!);
      return;
    }
    widget.onAllowed();
  }

  @override
  void dispose() {
    _expirationTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suspended = _moderation?.isActiveAt(DateTime.now()) == true;
    return widget.builder(context, suspended, _handleTap);
  }
}
