import 'package:baranguard/features/admin/moderation/models/citizen_moderation_model.dart';
import 'package:baranguard/features/admin/moderation/widgets/suspension_expiration_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late int builds;

  CitizenModerationModel suspension(int seconds, {bool lifted = false}) =>
      CitizenModerationModel(
        suspensionCount: 1,
        suspensionStartedAt: now
            .add(Duration(seconds: seconds))
            .subtract(const Duration(days: 1)),
        liftedAt: lifted ? now : null,
      );

  Widget screen(List<CitizenModerationModel> states) => MaterialApp(
    home: SuspensionExpirationRefresh(
      moderations: states,
      now: () => now,
      builder: (_) {
        builds++;
        return Material(
          child: ListView(
            children: [
              const TextField(key: ValueKey('search')),
              for (var i = 0; i < states.length; i++)
                Text(
                  '${states[i].isSuspendedAt(now) ? "Suspended" : "Active"} $i',
                ),
            ],
          ),
        );
      },
    ),
  );

  Future<void> advance(WidgetTester tester, int seconds) async {
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
  }

  setUp(() {
    now = DateTime(2026, 10, 18);
    builds = 0;
  });

  testWidgets('one expiration updates status and preserves search state', (
    tester,
  ) async {
    await tester.pumpWidget(screen([suspension(10)]));
    expect(find.text('Suspended 0'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Citizen query');
    await advance(tester, 11);
    expect(find.text('Active 0'), findsOneWidget);
    expect(find.text('Citizen query'), findsOneWidget);
  });

  testWidgets('schedules successive and simultaneous expirations', (
    tester,
  ) async {
    await tester.pumpWidget(
      screen([suspension(10), suspension(20), suspension(20)]),
    );
    await advance(tester, 11);
    expect(find.text('Active 0'), findsOneWidget);
    expect(find.text('Suspended 1'), findsOneWidget);
    await advance(tester, 10);
    expect(find.text('Active 1'), findsOneWidget);
    expect(find.text('Active 2'), findsOneWidget);
    final last = builds;
    await advance(tester, 60);
    expect(builds, last);
  });

  testWidgets('no timer for empty, expired, or lifted suspensions', (
    tester,
  ) async {
    for (final states in <List<CitizenModerationModel>>[
      [],
      [suspension(-1)],
      [suspension(10, lifted: true)],
    ]) {
      await tester.pumpWidget(screen(states));
      final last = builds;
      await advance(tester, 30);
      expect(builds, last);
    }
  });

  testWidgets('manual lift cancels pending expiration', (tester) async {
    await tester.pumpWidget(screen([suspension(10)]));
    await tester.pumpWidget(screen([suspension(10, lifted: true)]));
    expect(find.text('Active 0'), findsOneWidget);
    final last = builds;
    await advance(tester, 11);
    expect(builds, last);
  });

  testWidgets('new suspension and changed expiration reschedule one timer', (
    tester,
  ) async {
    await tester.pumpWidget(screen([]));
    await tester.pumpWidget(screen([suspension(10)]));
    await tester.pumpWidget(screen([suspension(20)]));
    final last = builds;
    await advance(tester, 11);
    expect(builds, last);
    expect(find.text('Suspended 0'), findsOneWidget);
    await advance(tester, 10);
    expect(builds, last + 1);
    expect(find.text('Active 0'), findsOneWidget);
  });

  testWidgets('repeated rebuilds do not accumulate expiration timers', (
    tester,
  ) async {
    final states = [suspension(10)];
    for (var i = 0; i < 5; i++) {
      await tester.pumpWidget(screen(states));
    }
    final last = builds;
    await advance(tester, 11);
    expect(builds, last + 1);
  });

  testWidgets('disposal cancels timer and reopening recalculates status', (
    tester,
  ) async {
    final states = [suspension(10)];
    await tester.pumpWidget(screen(states));
    await tester.pumpWidget(const SizedBox());
    final last = builds;
    await advance(tester, 11);
    expect(builds, last);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(screen(states));
    expect(find.text('Active 0'), findsOneWidget);
  });

  testWidgets(
    'background cancels timer and resume recalculates and reschedules',
    (tester) async {
      await tester.pumpWidget(screen([suspension(10), suspension(30)]));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final last = builds;
      await advance(tester, 11);
      expect(builds, last);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Active 0'), findsOneWidget);
      expect(find.text('Suspended 1'), findsOneWidget);
      await advance(tester, 20);
      expect(find.text('Active 1'), findsOneWidget);
    },
  );
}
