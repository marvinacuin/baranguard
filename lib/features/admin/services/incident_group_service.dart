import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

bool isGroupedReport(Map<String, dynamic> data) {
  return data["incidentGroupId"]?.toString().trim().isNotEmpty == true;
}

bool isEligibleIncidentGroupStatus(Map<String, dynamic> data) {
  final status = data["status"]?.toString() ?? "";
  return status == "Pending" || status == "In Progress";
}

class IncidentGroupService {
  IncidentGroupService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  static const int maximumGroupSize = 20;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReports() {
    return _firestore.collection("reports").snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchGroupMembers(
    String incidentGroupId,
  ) {
    return _firestore
        .collection("reports")
        .where("incidentGroupId", isEqualTo: incidentGroupId)
        .snapshots();
  }

  Future<String> linkReports({
    required String primaryReportId,
    required List<String> selectedReportIds,
  }) async {
    final admin = _auth.currentUser;
    if (admin == null) {
      throw StateError("Administrator is not authenticated.");
    }
    if (selectedReportIds.isEmpty) {
      throw ArgumentError("Select at least one related report.");
    }
    if (selectedReportIds.contains(primaryReportId)) {
      throw StateError("The primary report cannot be selected again.");
    }
    if (selectedReportIds.toSet().length != selectedReportIds.length) {
      throw StateError("A report was selected more than once.");
    }

    final reportIds = <String>[primaryReportId, ...selectedReportIds];
    if (reportIds.length > maximumGroupSize) {
      throw StateError("A related incident can contain up to 20 reports.");
    }

    var incidentGroupId = _firestore.collection("reports").doc().id;
    while (incidentGroupId == primaryReportId) {
      incidentGroupId = _firestore.collection("reports").doc().id;
    }
    final references = reportIds
        .map((reportId) => _firestore.collection("reports").doc(reportId))
        .toList(growable: false);

    await _firestore.runTransaction((transaction) async {
      final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final reference in references) {
        snapshots.add(await transaction.get(reference));
      }

      final primarySnapshot = snapshots.first;
      final primaryData = primarySnapshot.data();
      if (!primarySnapshot.exists || primaryData == null) {
        throw StateError("The primary report is no longer available.");
      }
      _validateEligible(primaryData, expectedReportId: primaryReportId);

      final category = primaryData["category"]?.toString() ?? "";

      for (var index = 1; index < snapshots.length; index++) {
        final snapshot = snapshots[index];
        final data = snapshot.data();
        if (!snapshot.exists || data == null) {
          throw StateError("A selected report is no longer available.");
        }
        _validateEligible(data, expectedReportId: reportIds[index]);
        if (data["category"]?.toString() != category) {
          throw StateError(
            "A selected report no longer matches this incident.",
          );
        }
      }

      for (final reference in references) {
        transaction.update(reference, {
          "incidentGroupId": incidentGroupId,
          "primaryReportId": primaryReportId,
          "groupedAt": FieldValue.serverTimestamp(),
          "groupedBy": admin.uid,
        });
      }
    });

    return incidentGroupId;
  }

  Future<int> moveGroupToInProgress({
    required String incidentGroupId,
    required String primaryReportId,
  }) async {
    _requireAuthenticatedAdmin();
    final initialMembers = await _loadCurrentGroup(
      incidentGroupId: incidentGroupId,
      primaryReportId: primaryReportId,
    );
    final notificationReferences = <String, DocumentReference>{
      for (final member in initialMembers)
        if (member.data["status"] == "Pending")
          member.id: _firestore.collection("notifications").doc(),
    };
    if (notificationReferences.isEmpty) {
      throw StateError("No Pending related reports remain.");
    }

    var updatedCount = 0;
    await _firestore.runTransaction((transaction) async {
      final members = await _readAndValidateGroup(
        transaction,
        initialMembers.map((member) => member.reference).toList(),
        incidentGroupId: incidentGroupId,
        primaryReportId: primaryReportId,
        allowedStatuses: const {"Pending", "In Progress"},
      );
      final pendingMembers = members
          .where((member) => member.data["status"] == "Pending")
          .toList();
      if (pendingMembers.isEmpty) {
        throw StateError("No Pending related reports remain.");
      }

      for (final member in pendingMembers) {
        transaction.update(member.reference, {
          "status": "In Progress",
          "inProgressAt": FieldValue.serverTimestamp(),
          "updatedAt": FieldValue.serverTimestamp(),
        });
        final notificationReference = notificationReferences[member.id];
        if (notificationReference == null) {
          throw StateError(
            "Related reports changed. Please reopen and try again.",
          );
        }
        transaction.set(notificationReference, {
          "notificationId": notificationReference.id,
          "userId": member.data["userId"],
          "reportId": member.id,
          "title": "Report In Progress",
          "message":
              "Your report is now In Progress. The barangay is currently "
              "working on this issue.",
          "status": "In Progress",
          "createdAt": FieldValue.serverTimestamp(),
          "isRead": false,
        });
      }
      updatedCount = pendingMembers.length;
    });
    return updatedCount;
  }

  Future<int> resolveGroup({
    required String incidentGroupId,
    required String primaryReportId,
    required String resolutionImageUrl,
    required String resolutionNote,
  }) async {
    _requireAuthenticatedAdmin();
    if (resolutionImageUrl.trim().isEmpty) {
      throw ArgumentError("Resolution proof is required.");
    }
    if (resolutionNote.trim().length < 20) {
      throw ArgumentError(
        "Resolution Note must contain at least 20 characters.",
      );
    }
    final initialMembers = await _loadCurrentGroup(
      incidentGroupId: incidentGroupId,
      primaryReportId: primaryReportId,
    );
    final notificationReferences = <String, DocumentReference>{
      for (final member in initialMembers)
        member.id: _firestore.collection("notifications").doc(),
    };

    await _firestore.runTransaction((transaction) async {
      final members = await _readAndValidateGroup(
        transaction,
        initialMembers.map((member) => member.reference).toList(),
        incidentGroupId: incidentGroupId,
        primaryReportId: primaryReportId,
        allowedStatuses: const {"In Progress"},
      );

      for (final member in members) {
        transaction.update(member.reference, {
          "status": "Resolved",
          "resolutionImageUrl": resolutionImageUrl,
          "resolutionNote": resolutionNote.trim(),
          "resolvedAt": FieldValue.serverTimestamp(),
          "updatedAt": FieldValue.serverTimestamp(),
        });
        final notificationReference = notificationReferences[member.id]!;
        transaction.set(notificationReference, {
          "notificationId": notificationReference.id,
          "userId": member.data["userId"],
          "reportId": member.id,
          "title": "Report Resolved",
          "message":
              "Your report has been marked as resolved. Tap to view the "
              "resolution proof.",
          "status": "Resolved",
          "createdAt": FieldValue.serverTimestamp(),
          "isRead": false,
        });
      }
    });
    return initialMembers.length;
  }

  Future<void> validateGroupForResolution({
    required String incidentGroupId,
    required String primaryReportId,
  }) async {
    _requireAuthenticatedAdmin();
    final members = await _loadCurrentGroup(
      incidentGroupId: incidentGroupId,
      primaryReportId: primaryReportId,
    );
    if (members.any((member) => member.data["status"] != "In Progress")) {
      throw StateError("Every related report must be In Progress first.");
    }
  }

  User _requireAuthenticatedAdmin() {
    final admin = _auth.currentUser;
    if (admin == null) {
      throw StateError("Administrator is not authenticated.");
    }
    return admin;
  }

  Future<List<_GroupMember>> _loadCurrentGroup({
    required String incidentGroupId,
    required String primaryReportId,
  }) async {
    final snapshot = await _firestore
        .collection("reports")
        .where("incidentGroupId", isEqualTo: incidentGroupId)
        .get();
    final members = snapshot.docs
        .map(
          (document) => _GroupMember(
            id: document.id,
            reference: document.reference,
            data: document.data(),
          ),
        )
        .toList(growable: false);
    _validateGroupMembers(
      members,
      incidentGroupId: incidentGroupId,
      primaryReportId: primaryReportId,
      allowedStatuses: const {"Pending", "In Progress"},
    );
    return members;
  }

  Future<List<_GroupMember>> _readAndValidateGroup(
    Transaction transaction,
    List<DocumentReference<Map<String, dynamic>>> references, {
    required String incidentGroupId,
    required String primaryReportId,
    required Set<String> allowedStatuses,
  }) async {
    final members = <_GroupMember>[];
    for (final reference in references) {
      final snapshot = await transaction.get(reference);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw StateError(
          "Related reports changed. Please reopen and try again.",
        );
      }
      members.add(
        _GroupMember(id: snapshot.id, reference: reference, data: data),
      );
    }
    _validateGroupMembers(
      members,
      incidentGroupId: incidentGroupId,
      primaryReportId: primaryReportId,
      allowedStatuses: allowedStatuses,
    );
    return members;
  }

  void _validateGroupMembers(
    List<_GroupMember> members, {
    required String incidentGroupId,
    required String primaryReportId,
    required Set<String> allowedStatuses,
  }) {
    if (members.isEmpty || members.length > maximumGroupSize) {
      throw StateError("Related reports changed. Please reopen and try again.");
    }
    var primaryFound = false;
    for (final member in members) {
      final data = member.data;
      if (data["reportId"]?.toString() != member.id ||
          data["incidentGroupId"]?.toString() != incidentGroupId ||
          data["primaryReportId"]?.toString() != primaryReportId ||
          data["isRemoved"] == true ||
          !allowedStatuses.contains(data["status"]?.toString())) {
        throw StateError(
          "Related reports changed. Please reopen and try again.",
        );
      }
      if (member.id == primaryReportId) {
        primaryFound = true;
        if (data["primaryReportId"]?.toString() != member.id) {
          throw StateError(
            "Related reports changed. Please reopen and try again.",
          );
        }
      }
      final userId = data["userId"]?.toString() ?? "";
      if (userId.isEmpty) {
        throw StateError("A related report owner is unavailable.");
      }
    }
    if (!primaryFound) {
      throw StateError("Related reports changed. Please reopen and try again.");
    }
  }

  void _validateEligible(
    Map<String, dynamic> data, {
    required String expectedReportId,
  }) {
    if (data["reportId"]?.toString() != expectedReportId) {
      throw StateError("Report identity is inconsistent.");
    }
    if (!isEligibleIncidentGroupStatus(data)) {
      throw StateError("Only Pending or In Progress reports can be linked.");
    }
    if (data["isRemoved"] == true) {
      throw StateError("Removed reports cannot be linked.");
    }
    if (isGroupedReport(data)) {
      throw StateError("A report already belongs to a related incident.");
    }
  }
}

class _GroupMember {
  const _GroupMember({
    required this.id,
    required this.reference,
    required this.data,
  });

  final String id;
  final DocumentReference<Map<String, dynamic>> reference;
  final Map<String, dynamic> data;
}
