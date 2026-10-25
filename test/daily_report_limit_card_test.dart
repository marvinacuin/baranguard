import 'dart:async';

import 'package:baranguard/core/theme/app_theme.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/features/dashboard/presentation/widgets/daily_report_limit_card.dart';
import 'package:baranguard/features/reports/services/report_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service extends Fake implements ReportService {
  final updates = StreamController<int?>.broadcast();
  final accounts = StreamController<String?>.broadcast();
  String? uid = 'citizen';
  @override
  String? get quotaUserId => uid;
  @override
  Stream<String?> watchQuotaUser() => accounts.stream;
  int subscriptions = 0;
  @override
  Stream<int?> watchDailyQuota() {
    subscriptions++;
    return updates.stream.map((value) => value);
  }
}

void main() {
  void background(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void resume(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets(
    'same-day resume and parent rebuilds retain count and one listener',
    (tester) async {
      final service = _Service();
      addTearDown(service.updates.close);
      addTearDown(service.accounts.close);
      Widget screen() => MaterialApp(
        home: Scaffold(body: DailyReportLimitCard(reportService: service)),
      );
      await tester.pumpWidget(screen());
      service.updates.add(null);
      await tester.pumpAndSettle();
      expect(find.textContaining('Loading daily quota'), findsOneWidget);
      expect(find.textContaining('Daily quota unavailable'), findsNothing);
      service.updates.add(3);
      await tester.pumpAndSettle();
      final progress = tester.element(
        find.byKey(const ValueKey('daily-quota-progress')),
      );
      final height = tester.getSize(find.byType(Card)).height;
      for (var i = 0; i < 3; i++) {
        background(tester);
        resume(tester);
        await tester.pumpAndSettle();
        service.updates.add(null);
        await tester.pumpAndSettle();
        await tester.pumpWidget(screen());
        expect(find.text('2 / 5'), findsOneWidget);
        expect(find.textContaining('Loading daily quota'), findsNothing);
        expect(find.textContaining('Daily quota unavailable'), findsNothing);
        expect(
          tester.element(find.byKey(const ValueKey('daily-quota-progress'))),
          same(progress),
        );
        expect(tester.getSize(find.byType(Card)).height, height);
        expect(service.subscriptions, 1);
      }
      service.updates.add(4);
      await tester.pumpAndSettle();
      expect(find.text('1 / 5'), findsOneWidget);
      expect(find.text('1 report remaining today'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(service.accounts.hasListener, isFalse);
    },
  );

  testWidgets('account change clears confirmed count before new account data', (
    tester,
  ) async {
    final service = _Service();
    addTearDown(service.updates.close);
    addTearDown(service.accounts.close);
    await tester.pumpWidget(
      MaterialApp(home: DailyReportLimitCard(reportService: service)),
    );
    service.updates.add(5);
    await tester.pumpAndSettle();
    service.uid = 'otherCitizen';
    service.accounts.add(service.uid);
    await tester.pumpAndSettle();
    expect(find.text('0 / 5'), findsNothing);
    expect(find.textContaining('Loading daily quota'), findsOneWidget);
    expect(service.subscriptions, 2);
    service.updates.add(null);
    await tester.pumpAndSettle();
    expect(find.text('0 / 5'), findsNothing);
    service.updates.add(1);
    await tester.pumpAndSettle();
    expect(find.text('4 / 5'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'genuine error hides stale data and resume retries failed listener',
    (tester) async {
      final service = _Service();
      addTearDown(service.updates.close);
      addTearDown(service.accounts.close);
      await tester.pumpWidget(
        MaterialApp(home: DailyReportLimitCard(reportService: service)),
      );
      service.updates.add(3);
      await tester.pumpAndSettle();
      service.updates.addError(StateError('permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 5'), findsNothing);
      expect(find.textContaining('Daily quota unavailable'), findsOneWidget);
      service.updates.add(null);
      await tester.pumpAndSettle();
      expect(find.textContaining('Daily quota unavailable'), findsOneWidget);
      background(tester);
      resume(tester);
      await tester.pumpAndSettle();
      expect(service.subscriptions, 2);
      service.updates.add(2);
      await tester.pumpAndSettle();
      expect(find.text('3 / 5'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final width in [320.0, 360.0, 393.0, 412.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('quota states at width=$width scale=$scale', (tester) async {
        final service = _Service();
        addTearDown(service.updates.close);
        addTearDown(service.accounts.close);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 852);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: DailyReportLimitCard(reportService: service),
              ),
            ),
          ),
        );
        expect(find.textContaining('Loading daily quota'), findsOneWidget);
        expect(find.text('5 / 5'), findsNothing);
        for (final count in [0, 1, 2, 3, 4, 5]) {
          final remaining = 5 - count;
          service.updates.add(count);
          await tester.pumpAndSettle();
          expect(find.text('$remaining / 5'), findsOneWidget);
          expect(
            find.textContaining(
              '$remaining ${remaining == 1 ? 'report' : 'reports'} remaining today',
            ),
            findsOneWidget,
          );
          expect(
            tester.widget<Text>(find.text('$remaining / 5')).style!.color,
            remaining == 0 ? AppColors.error : const Color(0xFF27844F),
          );
          final warning = find.textContaining('Daily Report Limit Reached');
          expect(warning, remaining == 0 ? findsOneWidget : findsNothing);
          if (remaining == 0) {
            expect(tester.widget<Text>(warning).style!.color, AppColors.error);
          }
          expect(find.text('Resets at 12:00 AM'), findsOneWidget);
          expect(
            tester
                .widget<Semantics>(
                  find.byKey(const ValueKey('daily-quota-progress')),
                )
                .properties
                .label,
            'Daily reports remaining: $remaining of 5',
          );
          for (var index = 0; index < 5; index++) {
            final segment = find.byKey(ValueKey('quota-segment-$index'));
            final decoration =
                tester.widget<Container>(segment).decoration! as BoxDecoration;
            expect(
              decoration.color,
              index < remaining
                  ? const Color(0xFF27844F)
                  : AppColors.subtleSurface,
            );
            expect(
              tester.getSize(segment).width,
              closeTo(
                tester
                    .getSize(find.byKey(const ValueKey('quota-segment-0')))
                    .width,
                0.01,
              ),
            );
          }
          expect(tester.takeException(), isNull);
        }
        expect(
          find.textContaining('Daily Report Limit Reached'),
          findsOneWidget,
        );
        expect(service.subscriptions, 1);
        service.updates.addError(StateError('offline'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Daily quota unavailable'), findsOneWidget);
        expect(find.text('5 / 5'), findsNothing);
        expect(find.text('0 / 5'), findsNothing);
        service.updates.add(3);
        await tester.pumpAndSettle();
        expect(find.text('2 / 5'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        expect(service.updates.hasListener, isFalse);
      });
    }
  }

  testWidgets('midnight switches stream and resume refreshes without polling', (
    tester,
  ) async {
    final service = _Service();
    addTearDown(service.updates.close);
    addTearDown(service.accounts.close);
    var now = DateTime.utc(2026, 10, 18, 15, 59, 59);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyReportLimitCard(reportService: service, now: () => now),
        ),
      ),
    );
    service.updates.add(5);
    await tester.pumpAndSettle();
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(service.subscriptions, 2);
    expect(find.text('0 / 5'), findsNothing);
    service.updates.add(0);
    await tester.pumpAndSettle();
    expect(find.text('5 / 5'), findsOneWidget);
    await tester.pump(const Duration(minutes: 5));
    expect(service.subscriptions, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(days: 1));
    await tester.pump(const Duration(days: 1));
    expect(service.subscriptions, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(service.subscriptions, 3);
    expect(find.text('5 / 5'), findsNothing);
    service.updates.add(1);
    await tester.pumpAndSettle();
    expect(find.text('4 / 5'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
