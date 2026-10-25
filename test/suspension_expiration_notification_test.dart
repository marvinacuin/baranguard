import 'package:baranguard/features/moderation/citizen_reporting_access.dart';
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
  late _Database database;
  late CitizenReportingAccessService service;
  Map<String, dynamic> state({
    int count = 1,
    bool active = false,
    bool lifted = false,
  }) {
    final duration = count == 1
        ? 1
        : count == 2
        ? 7
        : count == 3
        ? 30
        : 60;
    return {
      'suspensionCount': count,
      'suspensionStartedAt': Timestamp.fromDate(
        DateTime.now()
            .subtract(Duration(days: duration))
            .add(Duration(seconds: active ? 60 : -60)),
      ),
      'suspensionReason': 'Spam / Abuse of Reporting System',
      'suspensionExplanation': '',
      'liftedAt': lifted ? Timestamp.now() : null,
      'updatedAt': Timestamp.now(),
    };
  }

  setUp(() {
    database = _Database();
    service = CitizenReportingAccessService(firestore: database, auth: _Auth());
  });
  Future<void> check() =>
      service.ensureExpirationNotification(expectedUid: 'admin');
  test('missing suspension does not write', () async {
    await check();
    expect(database.documents, isEmpty);
  });
  for (final count in [1, 2, 3, 4, 5]) {
    test('duration tier $count: active skipped, expired delivered once', () async {
      database.documents['citizenModeration/admin'] = state(
        count: count,
        active: true,
      );
      await check();
      expect(database.documents, hasLength(1));
      database.documents['citizenModeration/admin'] = state(count: count);
      final before = Map<String, dynamic>.from(
        database.documents['citizenModeration/admin']!,
      );
      await check();
      final notification = database
          .documents['notifications/reportingSuspensionExpired_admin_$count']!;
      expect(notification['type'], 'reportingSuspensionExpired');
      expect(notification['title'], 'Reporting Access Restored');
      expect(
        notification['message'],
        'Your temporary reporting suspension has ended. You can now submit reports again.',
      );
      expect(notification['userId'], 'admin');
      expect(notification['suspensionNumber'], count);
      expect(notification['isRead'], false);
      expect(notification.containsKey('reportId'), false);
      expect(notification.containsKey('liftedAt'), false);
      notification['isRead'] = true;
      notification['deletedByCitizen'] = true;
      await check();
      await check();
      expect(notification['deletedByCitizen'], true);
      expect(database.documents, hasLength(2));
      expect(notification['isRead'], true);
      expect(database.documents['citizenModeration/admin'], before);
    });
  }
  test('manually lifted suspension never creates expiration notice', () async {
    database.documents['citizenModeration/admin'] = state(lifted: true);
    await check();
    expect(database.documents, hasLength(1));
  });
  test(
    'missing, malformed, and unsupported moderation fields fail closed',
    () async {
      for (final key in state().keys) {
        database.documents['citizenModeration/admin'] = state()..remove(key);
        await check();
        expect(database.documents, hasLength(1));
      }
      for (final data in [
        state()..['suspensionCount'] = 0,
        state()..['suspensionStartedAt'] = 'invalid',
        state()..['suspensionReason'] = 'Unsupported',
        state()..['suspensionReason'] = 'Other',
      ]) {
        database.documents['citizenModeration/admin'] = data;
        await check();
        expect(database.documents, hasLength(1));
      }
    },
  );
  test('wrong account does not perform notification creation', () async {
    database.documents['citizenModeration/admin'] = state();
    await service.ensureExpirationNotification(expectedUid: 'anotherCitizen');
    expect(database.documents, hasLength(1));
  });
  test('failed transaction commits nothing and later retry succeeds', () async {
    database.documents['citizenModeration/admin'] = state();
    database.failCommit = true;
    await expectLater(check(), throwsA(isA<FirebaseException>()));
    expect(database.documents, hasLength(1));
    database.failCommit = false;
    await check();
    expect(database.documents, hasLength(2));
  });
  test(
    'natural expiration boundary remains inclusive at every duration tier',
    () {
      for (final count in [1, 2, 3, 4, 5]) {
        final moderation = CitizenReportingModeration.fromMap(
          state(count: count),
        );
        expect(
          moderation.isActiveAt(
            moderation.naturalEnd.subtract(const Duration(microseconds: 1)),
          ),
          true,
        );
        expect(moderation.isActiveAt(moderation.naturalEnd), false);
      }
    },
  );
}

// ignore_for_file: subtype_of_sealed_class
