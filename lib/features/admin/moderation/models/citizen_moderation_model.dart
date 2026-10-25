import 'package:cloud_firestore/cloud_firestore.dart';

class CitizenModerationModel {
  const CitizenModerationModel({
    required this.suspensionCount,
    required this.suspensionStartedAt,
    required this.liftedAt,
  });

  final int suspensionCount;
  final DateTime suspensionStartedAt;
  final DateTime? liftedAt;

  factory CitizenModerationModel.fromMap(Map<String, dynamic> data) {
    final startedAt = data['suspensionStartedAt'];
    final liftedAt = data['liftedAt'];

    return CitizenModerationModel(
      suspensionCount: (data['suspensionCount'] as num?)?.toInt() ?? 0,
      suspensionStartedAt: startedAt is Timestamp
          ? startedAt.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      liftedAt: liftedAt is Timestamp ? liftedAt.toDate() : null,
    );
  }

  Duration get suspensionDuration {
    if (suspensionCount == 1) return const Duration(days: 1);
    if (suspensionCount == 2) return const Duration(days: 7);
    if (suspensionCount == 3) return const Duration(days: 30);
    return const Duration(days: 60);
  }

  DateTime get naturalEnd => suspensionStartedAt.add(suspensionDuration);

  bool isSuspendedAt(DateTime now) {
    return liftedAt == null && now.isBefore(naturalEnd);
  }
}
