import 'package:baranguard/features/admin/moderation/services/citizen_moderation_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

// Transaction doubles exercise the real service without accessing Firebase.
class _User extends Fake implements User {
  @override
  String get uid => 'admin';
}

class _Auth extends Fake implements FirebaseAuth {
  @override
  User? get currentUser => _User();
}

class _Document extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _Document(this.path);
  @override
  final String path;
  @override
  CollectionReference<Map<String, dynamic>> collection(String name) =>
      _Collection('$path/$name');
}

class _Collection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.path);
  @override
  final String path;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) =>
      _Document('$path/$id');
}

class _Snapshot<T extends Object?> extends Fake implements DocumentSnapshot<T> {
  _Snapshot(this.value);
  final T? value;
  @override
  bool get exists => value != null;
  @override
  T? data() => value;
}

class _Transaction extends Fake implements Transaction {
  _Transaction(this.database);
  final _Database database;
  final writes = <String, Map<String, dynamic>>{};
  @override
  Transaction update(DocumentReference reference, Map<Object, Object?> data) {
    writes[reference.path] = {
      ...database.documents[reference.path]!,
      ...data.map((key, value) => MapEntry(key as String, value)),
    };
    return this;
  }

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> reference,
  ) async => _Snapshot<T>(database.documents[reference.path] as T?);
  @override
  Transaction set<T>(
    DocumentReference<T> reference,
    T data, [
    SetOptions? options,
  ]) {
    writes[reference.path] = Map<String, dynamic>.from(data as Map);
    return this;
  }
}

class _Database extends Fake implements FirebaseFirestore {
  final documents = <String, Map<String, dynamic>>{};
  bool failCommit = false;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(path);
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final transaction = _Transaction(this);
    final result = await handler(transaction);
    if (failCommit) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
    }
    for (final entry in transaction.writes.entries) {
      documents[entry.key] = entry.value.map(
        (key, value) =>
            MapEntry(key, value is FieldValue ? Timestamp.now() : value),
      );
    }
    return result;
  }
}

void main() {
  group('manual suspension lifting', () {
    late _Database database;
    late CitizenModerationService service;
    setUp(() async {
      database = _Database();
      service = CitizenModerationService(firestore: database, auth: _Auth());
      await service.suspendReporting(
        citizenUid: 'affectedCitizen',
        reason: 'Spam / Abuse of Reporting System',
        explanation: '',
      );
    });

    for (final reason in ['  Appeal reviewed\nand approved.  ', 'x' * 500]) {
      test('delivers trimmed reason (${reason.length} characters) once', () async {
        final before = Map<String, dynamic>.from(
          database.documents['citizenModeration/affectedCitizen']!,
        );
        await service.liftSuspension(
          citizenUid: 'affectedCitizen',
          liftReason: reason,
        );
        final notification = database
            .documents['notifications/reportingSuspensionLifted_affectedCitizen_1']!;
        expect(notification['userId'], 'affectedCitizen');
        expect(
          notification['message'],
          'Your reporting access has been restored. You can submit new '
          'reports again.\n\nReason for lifting suspension:\n${reason.trim()}',
        );
        expect(notification['isRead'], false);
        expect(
          database
              .documents['citizenModeration/affectedCitizen/suspensionHistory/lift_1']!['liftReason'],
          reason.trim(),
        );
        final after = database.documents['citizenModeration/affectedCitizen']!;
        for (final key in before.keys.where(
          (key) => key != 'liftedAt' && key != 'updatedAt',
        )) {
          expect(after[key], before[key], reason: key);
        }
        await expectLater(
          service.liftSuspension(
            citizenUid: 'affectedCitizen',
            liftReason: reason,
          ),
          throwsA(isA<ModerationStateChangedException>()),
        );
        expect(
          database.documents.keys.where(
            (key) => key.startsWith('notifications/'),
          ),
          hasLength(2),
        );
      });
    }

    for (final reason in ['', '   ', 'x' * 501]) {
      test('rejects invalid reason (${reason.length} characters)', () async {
        final before = Map<String, Map<String, dynamic>>.from(
          database.documents,
        );
        await expectLater(
          service.liftSuspension(
            citizenUid: 'affectedCitizen',
            liftReason: reason,
          ),
          throwsA(isA<ModerationValidationException>()),
        );
        expect(database.documents, before);
      });
    }

    test('failed lifting creates no success notification or history', () async {
      final before = Map<String, Map<String, dynamic>>.from(database.documents);
      database.failCommit = true;
      await expectLater(
        service.liftSuspension(
          citizenUid: 'affectedCitizen',
          liftReason: 'Appeal approved',
        ),
        throwsA(isA<FirebaseException>()),
      );
      expect(database.documents, before);
    });
  });

  for (final explanation in ['', '  First line\nAdditional details  ']) {
    test(
      'suspension stores and delivers explanation ${explanation.isEmpty ? "empty" : "multiline"}',
      () async {
        final database = _Database();
        final service = CitizenModerationService(
          firestore: database,
          auth: _Auth(),
        );
        await service.suspendReporting(
          citizenUid: 'affectedCitizen',
          reason: 'Spam / Abuse of Reporting System',
          explanation: explanation,
        );
        final notification = database
            .documents['notifications/reportingSuspended_affectedCitizen_1']!;
        expect(notification['userId'], 'affectedCitizen');
        expect(notification['explanation'], explanation.trim());
        expect(notification['isRead'], isFalse);
        expect(notification['durationDays'], 1);
        expect(
          database
              .documents['citizenModeration/affectedCitizen']!['suspensionExplanation'],
          explanation.trim(),
        );
        expect(
          database
              .documents['citizenModeration/affectedCitizen/suspensionHistory/suspension_1']!['explanation'],
          explanation.trim(),
        );
        expect(
          database.documents.keys.where(
            (key) => key.startsWith('notifications/'),
          ),
          hasLength(1),
        );
      },
    );
  }

  test(
    'failed transaction does not commit suspension, history, or notification',
    () async {
      final database = _Database()..failCommit = true;
      final service = CitizenModerationService(
        firestore: database,
        auth: _Auth(),
      );
      await expectLater(
        service.suspendReporting(
          citizenUid: 'affectedCitizen',
          reason: 'Spam / Abuse of Reporting System',
          explanation: 'Details',
        ),
        throwsA(isA<FirebaseException>()),
      );
      expect(database.documents, isEmpty);
    },
  );

  test('repeated suspension does not create duplicate notifications', () async {
    final database = _Database();
    final service = CitizenModerationService(
      firestore: database,
      auth: _Auth(),
    );
    Future<void> suspend() => service.suspendReporting(
      citizenUid: 'affectedCitizen',
      reason: 'Spam / Abuse of Reporting System',
      explanation: 'Details',
    );
    await suspend();
    await expectLater(
      suspend(),
      throwsA(isA<ModerationStateChangedException>()),
    );
    expect(
      database.documents.keys.where((key) => key.startsWith('notifications/')),
      hasLength(1),
    );
  });

  test(
    'Other still requires explanation and rejects blank input before writing',
    () async {
      final database = _Database();
      final service = CitizenModerationService(
        firestore: database,
        auth: _Auth(),
      );
      await expectLater(
        service.suspendReporting(
          citizenUid: 'affectedCitizen',
          reason: 'Other',
          explanation: '  ',
        ),
        throwsA(isA<ModerationValidationException>()),
      );
      expect(database.documents, isEmpty);
    },
  );

  test(
    'explanations over 500 characters are rejected before writing',
    () async {
      final database = _Database();
      final service = CitizenModerationService(
        firestore: database,
        auth: _Auth(),
      );
      await expectLater(
        service.suspendReporting(
          citizenUid: 'affectedCitizen',
          reason: 'Spam / Abuse of Reporting System',
          explanation: 'x' * 501,
        ),
        throwsA(isA<ModerationValidationException>()),
      );
      expect(database.documents, isEmpty);
    },
  );

  test('existing suspension duration schedule is preserved', () {
    expect([1, 2, 3, 4, 5].map(CitizenModerationService.durationDaysForCount), [
      1,
      7,
      30,
      60,
      60,
    ]);
  });
}

// SDK reference implementations below are test doubles, never production objects.
// ignore_for_file: subtype_of_sealed_class
