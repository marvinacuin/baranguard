// ignore_for_file: subtype_of_sealed_class

import 'package:baranguard/features/reports/services/report_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'citizen';
}

class _Auth extends Fake implements FirebaseAuth {
  @override
  User? get currentUser => _User();
}

class _Snapshot extends Fake implements DocumentSnapshot<Map<String, dynamic>> {
  _Snapshot(this.value, {this.cached = false, this.pending = false});
  final Map<String, dynamic>? value;
  final bool cached;
  final bool pending;
  @override
  SnapshotMetadata get metadata => _Metadata(cached, pending);
  @override
  bool get exists => value != null;
  @override
  Map<String, dynamic>? data() => value;
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.isFromCache, this.hasPendingWrites);
  @override
  final bool isFromCache;
  @override
  final bool hasPendingWrites;
}

class _Document extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _Document(this.database);
  final _Database database;
  @override
  String get id => 'newReport';
  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    expect(includeMetadataChanges, isTrue);
    if (database.snapshots != null) return database.snapshots!;
    if (database.error != null) return Stream.error(database.error!);
    return Stream.value(_Snapshot(database.data, cached: database.cached));
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    database.source = options?.source;
    if (database.error != null) throw database.error!;
    return _Snapshot(database.data);
  }
}

class _Collection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.database);
  final _Database database;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) {
    database.documentId = id;
    return _Document(database);
  }
}

class _Database extends Fake implements FirebaseFirestore {
  Map<String, dynamic>? data;
  Object? error;
  bool cached = false;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? snapshots;
  Source? source;
  String? documentId;
  bool failCommit = false;
  Map<String, dynamic>? report;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    expect(path, anyOf('dailyReportQuotas', 'reports'));
    return _Collection(this);
  }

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
    data = transaction.quota;
    report = transaction.report;
    return result;
  }
}

class _Transaction extends Fake implements Transaction {
  _Transaction(this.database);
  final _Database database;
  Map<String, dynamic>? quota;
  Map<String, dynamic>? report;
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> reference,
  ) async => _Snapshot(database.data) as DocumentSnapshot<T>;
  @override
  Transaction set<T>(
    DocumentReference<T> reference,
    T value, [
    SetOptions? options,
  ]) {
    final map = Map<String, dynamic>.from(value as Map);
    if (map.containsKey('reportIds')) {
      quota = map;
    } else {
      report = map;
    }
    return this;
  }
}

void main() {
  test(
    'cached and pending snapshots synchronize without exposing unconfirmed counts',
    () async {
      final database = _Database()
        ..snapshots = Stream.fromIterable([
          _Snapshot({
            'reportIds': ['cached'],
          }, cached: true),
          _Snapshot({
            'reportIds': ['1', '2', '3'],
          }),
          _Snapshot({
            'reportIds': ['1', '2', '3', 'pending'],
          }, pending: true),
          _Snapshot({
            'reportIds': ['1', '2', '3', '4'],
          }),
        ]);
      final service = ReportService(firestore: database, auth: _Auth());
      expect(await service.watchDailyQuota().toList(), [null, 3, null, 4]);
    },
  );
  for (final code in ['permission-denied', 'unavailable']) {
    test('display stream preserves genuine $code failures', () async {
      final error = FirebaseException(plugin: 'cloud_firestore', code: code);
      final database = _Database()..error = error;
      await expectLater(
        ReportService(
          firestore: database,
          auth: _Auth(),
        ).watchDailyQuota().first,
        throwsA(same(error)),
      );
    });
  }
  for (final count in [0, 1, 3, 5]) {
    test('display stream reads quota IDs for $count used slots', () async {
      final database = _Database()
        ..data = {'reportIds': List.generate(count, (i) => 'report$i')};
      final service = ReportService(firestore: database, auth: _Auth());
      expect(await service.watchDailyQuota().first, count);
      expect(database.documentId, startsWith('citizen_'));
    });
  }
  test('display stream confirms missing server document as zero', () async {
    expect(
      await ReportService(
        firestore: _Database(),
        auth: _Auth(),
      ).watchDailyQuota().first,
      0,
    );
  });
  test(
    'display stream marks cached absence as syncing and propagates read errors',
    () async {
      final database = _Database()..cached = true;
      final service = ReportService(firestore: database, auth: _Auth());
      expect(await service.watchDailyQuota().first, isNull);
      database.error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
      );
      await expectLater(
        service.watchDailyQuota().first,
        throwsA(isA<FirebaseException>()),
      );
    },
  );
  test('reset calculation uses Philippine midnight at month boundary', () {
    expect(
      ReportService.nextDailyQuotaReset(DateTime.utc(2026, 10, 31, 15, 59)),
      DateTime.utc(2026, 10, 31, 16),
    );
    expect(
      ReportService.nextDailyQuotaReset(DateTime.utc(2026, 10, 31, 16)),
      DateTime.utc(2026, 11, 1, 16),
    );
  });
  Future<void> submit(ReportService service) => service.submitReport(
    category: 'Flood',
    description: 'Test',
    purokSubdivision: 'Purok 1',
    latitude: 14.3,
    longitude: 121.07,
    imageUrl: 'https://example.test/photo',
  );

  test(
    'quota filled by another device after precheck still blocks final write',
    () async {
      final database = _Database()
        ..data = {
          'reportIds': ['1', '2', '3', '4'],
        };
      final service = ReportService(firestore: database, auth: _Auth());
      await service.checkDailyQuota();
      database.data = {
        'reportIds': ['1', '2', '3', '4', '5'],
      };
      await expectLater(
        submit(service),
        throwsA(isA<DailyReportLimitException>()),
      );
      expect(database.report, isNull);
      expect(database.data!['reportIds'], hasLength(5));
    },
  );

  test('failed report transaction leaves quota unchanged', () async {
    final database = _Database()
      ..data = {
        'reportIds': ['1'],
      }
      ..failCommit = true;
    final service = ReportService(firestore: database, auth: _Auth());
    await service.checkDailyQuota();
    await expectLater(submit(service), throwsA(isA<FirebaseException>()));
    expect(database.report, isNull);
    expect(database.data!['reportIds'], ['1']);
  });

  test('valid submission commits report and quota together', () async {
    final database = _Database();
    final service = ReportService(firestore: database, auth: _Auth());
    await service.checkDailyQuota();
    await submit(service);
    expect(database.report!['status'], 'Pending');
    expect(database.data!['reportIds'], ['newReport']);
  });

  for (var count = 0; count <= 5; count++) {
    test('server precheck with $count reports', () async {
      final database = _Database()
        ..data = {'reportIds': List.generate(count, (i) => 'report$i')};
      final service = ReportService(firestore: database, auth: _Auth());
      if (count < 5) {
        await service.checkDailyQuota();
      } else {
        await expectLater(
          service.checkDailyQuota(),
          throwsA(isA<DailyReportLimitException>()),
        );
      }
      expect(database.source, Source.server);
      final date = DateTime.now().toUtc().add(const Duration(hours: 8));
      final key =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';
      expect(database.documentId, 'citizen_$key');
      expect(database.data!['reportIds'], hasLength(count));
    });
  }

  test('missing server document allows the precheck', () async {
    final database = _Database();
    await ReportService(firestore: database, auth: _Auth()).checkDailyQuota();
    expect(database.source, Source.server);
    expect(database.data, isNull);
  });

  for (final code in ['unavailable', 'permission-denied']) {
    test('$code read failure propagates without a limit exception', () async {
      final error = FirebaseException(plugin: 'cloud_firestore', code: code);
      final database = _Database()..error = error;
      await expectLater(
        ReportService(firestore: database, auth: _Auth()).checkDailyQuota(),
        throwsA(same(error)),
      );
    });
  }

  test('malformed quota is rejected rather than treated as zero', () async {
    final database = _Database()..data = {'reportIds': null};
    await expectLater(
      ReportService(firestore: database, auth: _Auth()).checkDailyQuota(),
      throwsStateError,
    );
  });
}
