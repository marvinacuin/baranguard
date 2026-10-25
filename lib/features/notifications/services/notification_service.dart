import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class NotificationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  // =========================
  // WATCH USER NOTIFICATIONS
  // =========================

  Stream<QuerySnapshot<Map<String, dynamic>>> watchNotifications() {
    final user = _auth.currentUser;

    if (user == null) {
      return const Stream.empty();
    }

    return _firestore
        .collection("notifications")
        .where("userId", isEqualTo: user.uid)
        .orderBy("createdAt", descending: true)
        .snapshots();
  }

  // =========================
  // MARK AS READ
  // =========================

  Future<void> markAsRead(String notificationId) async {
    await _firestore.collection("notifications").doc(notificationId).update({
      "isRead": true,
    });
  }

  // =========================
  // CREATE NOTIFICATION
  // =========================

  Future<void> setHidden(String notificationId, bool hidden) async {
    await _firestore.collection('notifications').doc(notificationId).update({
      'deletedByCitizen': hidden,
    });
  }

  Future<void> createNotification({
    required String userId,
    required String reportId,
    required String title,
    required String message,
    required String status,
  }) async {
    final notificationRef = _firestore.collection("notifications").doc();

    await notificationRef.set({
      "notificationId": notificationRef.id,
      "userId": userId,
      "reportId": reportId,
      "title": title,
      "message": message,
      "status": status,
      "createdAt": FieldValue.serverTimestamp(),
      "isRead": false,
    });
  }
}
