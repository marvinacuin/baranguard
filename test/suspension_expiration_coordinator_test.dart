import 'dart:async';
import 'package:baranguard/features/moderation/citizen_reporting_access.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service extends Fake implements CitizenReportingAccessService {
  final calls = <String>[];
  Completer<void>? pending;
  bool fail = false;
  @override
  Future<void> ensureExpirationNotification({
    required String expectedUid,
  }) async {
    calls.add(expectedUid);
    if (pending != null) await pending!.future;
    if (fail) throw StateError('offline');
  }
}

void main() {
  test(
    'startup/resume throttling never overlaps and rechecks after the window',
    () async {
      final service = _Service()..pending = Completer<void>();
      var now = DateTime(2026, 10, 21);
      final coordinator = SuspensionExpirationCheckCoordinator(
        service,
        now: () => now,
      );
      final first = coordinator.check('citizen');
      await coordinator.check('citizen');
      await coordinator.check('citizen');
      expect(service.calls, ['citizen']);
      service.pending!.complete();
      await first;
      await coordinator.check('citizen');
      expect(service.calls, hasLength(1));
      now = now.add(const Duration(seconds: 11));
      await coordinator.check('citizen');
      expect(service.calls, hasLength(2));
    },
  );
  test(
    'logout and account changes clear user-specific state and queue only the current account',
    () async {
      final service = _Service()..pending = Completer<void>();
      final coordinator = SuspensionExpirationCheckCoordinator(service);
      final first = coordinator.check('first');
      await coordinator.check(null);
      await coordinator.check('second');
      service.pending!.complete();
      await first;
      await Future<void>.delayed(Duration.zero);
      expect(service.calls, ['first', 'second']);
      coordinator.dispose();
      await coordinator.check('third');
      expect(service.calls, ['first', 'second']);
    },
  );
  test('offline failure is swallowed; later resume can retry', () async {
    final service = _Service()..fail = true;
    var now = DateTime(2026, 10, 21);
    final coordinator = SuspensionExpirationCheckCoordinator(
      service,
      now: () => now,
    );
    await coordinator.check('citizen');
    await coordinator.check('citizen');
    expect(service.calls, hasLength(1));
    service.fail = false;
    now = now.add(const Duration(seconds: 11));
    await coordinator.check('citizen');
    expect(service.calls, hasLength(2));
  });
}
