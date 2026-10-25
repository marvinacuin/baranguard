import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/report_model.dart';

class DailyReportLimitException implements Exception {
  const DailyReportLimitException();
}

class ReportService {
  static const int _dailyReportLimit = 5;
  static const Duration _philippineUtcOffset = Duration(hours: 8);

  ReportService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static int get dailyReportLimit => _dailyReportLimit;

  static DateTime nextDailyQuotaReset(DateTime now) {
    final local = now.toUtc().add(_philippineUtcOffset);
    return DateTime.utc(
      local.year,
      local.month,
      local.day + 1,
    ).subtract(_philippineUtcOffset);
  }

  String? get quotaUserId => _auth.currentUser?.uid;

  Stream<String?> watchQuotaUser() =>
      _auth.authStateChanges().map((user) => user?.uid).distinct();

  /// Null means synchronization; only server-confirmed data supplies a count.
  Stream<int?> watchDailyQuota() {
    final user = _auth.currentUser;
    if (user == null) return Stream.error(StateError('No authenticated user.'));
    final dayKey = _philippineDayKey(DateTime.now());
    return _firestore
        .collection('dailyReportQuotas')
        .doc('${user.uid}_$dayKey')
        .snapshots(includeMetadataChanges: true)
        .map((snapshot) {
          if (snapshot.metadata.isFromCache ||
              snapshot.metadata.hasPendingWrites) {
            return null;
          }
          if (!snapshot.exists) return 0;
          final ids = snapshot.data()?['reportIds'];
          if (ids is! List ||
              ids.any((id) => id is! String) ||
              ids.length > _dailyReportLimit) {
            throw StateError('Invalid daily report quota data.');
          }
          return ids.length;
        });
  }

  /// Informational only; submitReport still enforces quota atomically.
  Future<void> checkDailyQuota() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not logged in.');
    for (var attempt = 0; attempt < 2; attempt++) {
      final dayKey = _philippineDayKey(DateTime.now());
      try {
        final snapshot = await _firestore
            .collection('dailyReportQuotas')
            .doc('${user.uid}_$dayKey')
            .get(const GetOptions(source: Source.server));
        if (attempt == 0 && _philippineDayKey(DateTime.now()) != dayKey) {
          continue;
        }
        if (!snapshot.exists) return;
        final reportIds = snapshot.data()?['reportIds'];
        if (reportIds is! List || reportIds.any((id) => id is! String)) {
          throw StateError('Invalid daily report quota data.');
        }
        if (reportIds.length >= _dailyReportLimit) {
          throw const DailyReportLimitException();
        }
        return;
      } on FirebaseException catch (error) {
        if (attempt == 0 &&
            error.code == 'permission-denied' &&
            _philippineDayKey(DateTime.now()) != dayKey) {
          continue;
        }
        rethrow;
      }
    }
  }

  Future<void> submitReport({
    required String category,
    required String description,
    required String purokSubdivision,
    required double latitude,
    required double longitude,
    required String imageUrl,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception("User not logged in.");
    }

    final reportReference = _firestore.collection("reports").doc();
    final now = DateTime.now();
    final report = ReportModel(
      reportId: reportReference.id,
      userId: user.uid,
      category: category,
      description: description,
      purokSubdivision: purokSubdivision,
      imageUrl: imageUrl,
      latitude: latitude,
      longitude: longitude,
      status: "Pending",
      createdAt: now,
      updatedAt: now,
    );

    for (var attempt = 0; attempt < 2; attempt++) {
      final dayKey = _philippineDayKey(DateTime.now());
      final quotaReference = _firestore
          .collection("dailyReportQuotas")
          .doc("${user.uid}_$dayKey");

      try {
        await _firestore.runTransaction((transaction) async {
          final quotaSnapshot = await transaction.get(quotaReference);
          final existingReportIds = quotaSnapshot.exists
              ? List<String>.from(
                  quotaSnapshot.data()?["reportIds"] as List<dynamic>? ??
                      const [],
                )
              : <String>[];

          if (existingReportIds.length >= _dailyReportLimit) {
            throw const DailyReportLimitException();
          }

          final updatedReportIds = [...existingReportIds, reportReference.id];

          transaction.set(reportReference, report.toMap());
          transaction.set(quotaReference, {
            "ownerUid": user.uid,
            "dayKey": dayKey,
            "reportIds": updatedReportIds,
            "updatedAt": FieldValue.serverTimestamp(),
          });
        });
        return;
      } on FirebaseException catch (error) {
        final currentDayKey = _philippineDayKey(DateTime.now());
        final crossedPhilippineMidnight = currentDayKey != dayKey;
        if (attempt == 0 &&
            error.code == "permission-denied" &&
            crossedPhilippineMidnight) {
          continue;
        }
        rethrow;
      }
    }
  }

  String _philippineDayKey(DateTime dateTime) {
    final philippineTime = dateTime.toUtc().add(_philippineUtcOffset);
    final month = philippineTime.month.toString().padLeft(2, "0");
    final day = philippineTime.day.toString().padLeft(2, "0");
    return "${philippineTime.year}-$month-$day";
  }

  // =========================
  // WATCH ACTIVE REPORTS
  // =========================
  //
  // Pending       → SHOW
  // In Progress  → SHOW
  // Resolved      → HIDE
  //
  // =========================

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReports() {
    return _firestore
        .collection("reports")
        .where("status", whereIn: ["Pending", "In Progress"])
        .orderBy("createdAt", descending: true)
        .snapshots();
  }
}
