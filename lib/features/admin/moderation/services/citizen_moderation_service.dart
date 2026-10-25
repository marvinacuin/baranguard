import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/citizen_moderation_model.dart';

class AdminCitizenReport {
  const AdminCitizenReport({
    required this.documentId,
    required this.citizenUid,
    required this.data,
  });

  final String documentId;
  final String citizenUid;
  final Map<String, dynamic> data;

  DateTime get activityTime {
    final value = data['updatedAt'] ?? data['createdAt'];
    return value is Timestamp
        ? value.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
  }

  DateTime get createdAt {
    final value = data['createdAt'];
    return value is Timestamp
        ? value.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
  }

  bool get isRemoved => data['isRemoved'] == true;
  String get status => data['status']?.toString() ?? 'Pending';
}

class ServerSnapshot<T> {
  const ServerSnapshot({required this.data, required this.isFromCache});

  final T data;
  final bool isFromCache;
}

class CitizenModerationService {
  CitizenModerationService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const suspensionReasons = <String>[
    'Repeated False / Invalid Reports',
    'Repeated Inappropriate Content',
    'Spam / Abuse of Reporting System',
    'Repeated Test / Accidental Reports',
    'Misuse of Reporting Feature',
    'Repeated Reports Outside Barangay Sto. Tomas',
    'Other',
  ];

  Future<void> verifyServerAvailability() async {
    await _firestore
        .collection('reports')
        .limit(1)
        .get(const GetOptions(source: Source.server));
  }

  Stream<ServerSnapshot<List<AdminCitizenReport>>> watchReportActivity() {
    return _firestore
        .collection('reports')
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => ServerSnapshot(
            data: snapshot.docs
                .map(
                  (document) => AdminCitizenReport(
                    documentId: document.id,
                    citizenUid: document.data()['userId']?.toString() ?? '',
                    data: document.data(),
                  ),
                )
                .where((report) => report.citizenUid.isNotEmpty)
                .toList(growable: false),
            isFromCache: snapshot.metadata.isFromCache,
          ),
        );
  }

  Stream<ServerSnapshot<Map<String, CitizenModerationModel>>>
  watchModerationStates() {
    return _firestore
        .collection('citizenModeration')
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => ServerSnapshot(
            data: {
              for (final document in snapshot.docs)
                document.id: CitizenModerationModel.fromMap(document.data()),
            },
            isFromCache: snapshot.metadata.isFromCache,
          ),
        );
  }

  Stream<ServerSnapshot<CitizenModerationModel?>> watchModerationState(
    String citizenUid,
  ) {
    return _firestore
        .collection('citizenModeration')
        .doc(citizenUid)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => ServerSnapshot(
            data: snapshot.exists
                ? CitizenModerationModel.fromMap(snapshot.data()!)
                : null,
            isFromCache: snapshot.metadata.isFromCache,
          ),
        );
  }

  Future<void> suspendReporting({
    required String citizenUid,
    required String reason,
    required String explanation,
  }) async {
    final admin = _auth.currentUser;
    if (admin == null) throw const ModerationAuthenticationException();

    final cleanExplanation = explanation.trim();
    if (!suspensionReasons.contains(reason) ||
        reason.length > 100 ||
        cleanExplanation.length > 500 ||
        (reason == 'Other' && cleanExplanation.isEmpty)) {
      throw const ModerationValidationException();
    }

    final moderationReference = _firestore
        .collection('citizenModeration')
        .doc(citizenUid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(moderationReference);
      final current = snapshot.exists
          ? CitizenModerationModel.fromMap(snapshot.data()!)
          : null;

      if (current?.isSuspendedAt(DateTime.now()) == true) {
        throw const ModerationStateChangedException();
      }

      final nextCount = (current?.suspensionCount ?? 0) + 1;
      final durationDays = durationDaysForCount(nextCount);
      final historyReference = moderationReference
          .collection('suspensionHistory')
          .doc('suspension_$nextCount');
      final notificationId = 'reportingSuspended_${citizenUid}_$nextCount';
      final notificationReference = _firestore
          .collection('notifications')
          .doc(notificationId);

      transaction.set(moderationReference, {
        'suspensionCount': nextCount,
        'suspensionStartedAt': FieldValue.serverTimestamp(),
        'suspensionReason': reason,
        'suspensionExplanation': cleanExplanation,
        'liftedAt': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(historyReference, {
        'eventType': 'suspended',
        'suspensionNumber': nextCount,
        'durationDays': durationDays,
        'reason': reason,
        'explanation': cleanExplanation,
        'startedAt': FieldValue.serverTimestamp(),
        'performedBy': admin.uid,
      });
      transaction.set(notificationReference, {
        'notificationId': notificationId,
        'userId': citizenUid,
        'type': 'reportingSuspended',
        'title': 'Reporting Temporarily Suspended',
        'message':
            'New-report submission is temporarily unavailable. You can '
            'continue using other BARANGUARD features.',
        'reason': reason,
        'explanation': cleanExplanation,
        'suspensionNumber': nextCount,
        'durationDays': durationDays,
        'suspensionStartedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });
    });
  }

  Future<void> liftSuspension({
    required String citizenUid,
    required String liftReason,
  }) async {
    final admin = _auth.currentUser;
    if (admin == null) throw const ModerationAuthenticationException();

    final cleanReason = liftReason.trim();
    if (cleanReason.isEmpty || cleanReason.length > 500) {
      throw const ModerationValidationException();
    }

    final moderationReference = _firestore
        .collection('citizenModeration')
        .doc(citizenUid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(moderationReference);
      if (!snapshot.exists) throw const ModerationStateChangedException();

      final current = CitizenModerationModel.fromMap(snapshot.data()!);
      if (!current.isSuspendedAt(DateTime.now())) {
        throw const ModerationStateChangedException();
      }

      final historyReference = moderationReference
          .collection('suspensionHistory')
          .doc('lift_${current.suspensionCount}');
      final notificationId =
          'reportingSuspensionLifted_${citizenUid}_${current.suspensionCount}';
      final notificationReference = _firestore
          .collection('notifications')
          .doc(notificationId);

      transaction.update(moderationReference, {
        'liftedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(historyReference, {
        'eventType': 'lifted',
        'suspensionNumber': current.suspensionCount,
        'liftReason': cleanReason,
        'liftedAt': FieldValue.serverTimestamp(),
        'performedBy': admin.uid,
      });
      transaction.set(notificationReference, {
        'notificationId': notificationId,
        'userId': citizenUid,
        'type': 'reportingSuspensionLifted',
        'title': 'Reporting Suspension Lifted',
        'message':
            'Your reporting access has been restored. You can submit new '
            'reports again.\n\n'
            'Reason for lifting suspension:\n$cleanReason',
        'suspensionNumber': current.suspensionCount,
        'liftedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });
    });
  }

  static int durationDaysForCount(int count) {
    if (count == 1) return 1;
    if (count == 2) return 7;
    if (count == 3) return 30;
    return 60;
  }

  static String anonymousDisplayId(String uid) {
    // Stable 32-bit DJB2-style hash for UI pseudonymization only.
    var hash = 5381;
    for (final codeUnit in uid.codeUnits) {
      hash = (((hash << 5) + hash) ^ codeUnit) & 0xFFFFFFFF;
    }
    return 'Citizen ${hash.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }
}

class ModerationAuthenticationException implements Exception {
  const ModerationAuthenticationException();
}

class ModerationValidationException implements Exception {
  const ModerationValidationException();
}

class ModerationStateChangedException implements Exception {
  const ModerationStateChangedException();
}
