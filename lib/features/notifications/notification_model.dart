import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationModel {
  final String notificationId;
  final String userId;
  final String? reportId;
  final String title;
  final String message;
  final String? status;
  final String? type;
  final String? reason;
  final String? explanation;
  final int? suspensionNumber;
  final int? durationDays;
  final DateTime? suspensionStartedAt;
  final DateTime? liftedAt;
  final DateTime createdAt;
  final bool isRead;

  NotificationModel({
    required this.notificationId,
    required this.userId,
    this.reportId,
    required this.title,
    required this.message,
    this.status,
    this.type,
    this.reason,
    this.explanation,
    this.suspensionNumber,
    this.durationDays,
    this.suspensionStartedAt,
    this.liftedAt,
    required this.createdAt,
    required this.isRead,
  });

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      "notificationId": notificationId,
      "userId": userId,
      "title": title,
      "message": message,
      "createdAt": Timestamp.fromDate(createdAt),
      "isRead": isRead,
    };
    if (reportId != null) map["reportId"] = reportId;
    if (status != null) map["status"] = status;
    if (type != null) map["type"] = type;
    if (reason != null) map["reason"] = reason;
    if (explanation != null) map["explanation"] = explanation;
    if (suspensionNumber != null) {
      map["suspensionNumber"] = suspensionNumber;
    }
    if (durationDays != null) map["durationDays"] = durationDays;
    if (suspensionStartedAt != null) {
      map["suspensionStartedAt"] = Timestamp.fromDate(suspensionStartedAt!);
    }
    if (liftedAt != null) map["liftedAt"] = Timestamp.fromDate(liftedAt!);
    return map;
  }

  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    return NotificationModel(
      notificationId: map["notificationId"] ?? "",
      userId: map["userId"] ?? "",
      reportId: map["reportId"]?.toString(),
      title: map["title"] ?? "",
      message: map["message"] ?? "",
      status: map["status"]?.toString(),
      type: map["type"]?.toString(),
      reason: map["reason"]?.toString(),
      explanation: map["explanation"]?.toString(),
      suspensionNumber: (map["suspensionNumber"] as num?)?.toInt(),
      durationDays: (map["durationDays"] as num?)?.toInt(),
      suspensionStartedAt: _dateTime(map["suspensionStartedAt"]),
      liftedAt: _dateTime(map["liftedAt"]),
      createdAt:
          _dateTime(map["createdAt"]) ?? DateTime.fromMillisecondsSinceEpoch(0),
      isRead: map["isRead"] ?? false,
    );
  }

  static DateTime? _dateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
