import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:baranguard/features/notifications/widgets/notification_inbox.dart';

void main() {
  final now = DateTime(2026, 10, 21, 12);
  test('relative timestamps handle boundaries, invalid and future values', () {
    for (final pair in <(Object?, String)>[
      (null, 'Time unavailable'),
      ('bad', 'Time unavailable'),
      (now.add(const Duration(hours: 1)), 'Time unavailable'),
      (now.add(const Duration(seconds: 10)), 'Just now'),
      (now, 'Just now'),
      (now.subtract(const Duration(minutes: 1)), '1 min ago'),
      (now.subtract(const Duration(minutes: 15)), '15 min ago'),
      (now.subtract(const Duration(hours: 2)), '2h ago'),
      (now.subtract(const Duration(days: 1)), 'Yesterday'),
      (now.subtract(const Duration(days: 3)), '3d ago'),
      (now.subtract(const Duration(days: 8)), 'Oct 13, 2026'),
    ]) {
      expect(relativeNotificationTime(pair.$1, now), pair.$2);
    }
  });

  List<InboxEntry> entries() => [
    (
      id: 'unread',
      data: {
        'title': 'New report',
        'isRead': false,
        'createdAt': DateTime.now(),
      },
    ),
    (id: 'read', data: {'title': 'Old report', 'isRead': true}),
    (
      id: 'hidden',
      data: {
        'title': 'Hidden report',
        'isRead': false,
        'deletedByCitizen': true,
      },
    ),
  ];

  Future<void> show(
    WidgetTester tester, {
    Future<void> Function(String, bool)? write,
    VoidCallback? onTap,
    List<InboxEntry>? data,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: NotificationInbox(
              entries: data ?? entries(),
              setHidden: write ?? (_, _) async {},
              itemBuilder: (context, entry, time) => Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  onTap: onTap,
                  title: Text(entry.data['title'] as String),
                  subtitle: Text(time),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> reveal(WidgetTester tester) async {
    await tester.drag(find.text('New report'), const Offset(-240, 0));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'All defaults, legacy documents visible, filters preserve order and counts',
    (tester) async {
      final writes = <String>[];
      await show(tester, write: (id, hidden) async => writes.add(id));
      expect(find.text('New report'), findsOneWidget);
      expect(find.text('Old report'), findsOneWidget);
      expect(find.text('Hidden report'), findsNothing);
      expect(find.text('Unread (1)'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('New report')).dy,
        lessThan(tester.getTopLeft(find.text('Old report')).dy),
      );
      await tester.tap(find.text('Unread (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Old report'), findsNothing);
      expect(find.text('New report'), findsOneWidget);
      expect(writes, isEmpty);
    },
  );

  testWidgets('correct All and Unread empty states', (tester) async {
    await show(tester, data: []);
    expect(find.text('No notifications yet.'), findsOneWidget);
    await tester.tap(find.text('Unread (0)'));
    await tester.pumpAndSettle();
    expect(find.text("You're all caught up!"), findsOneWidget);
  });

  testWidgets(
    'server hide and restore updates do not leave a stale local override',
    (tester) async {
      var data = entries();
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return NotificationInbox(
                  entries: data,
                  setHidden: (id, hidden) async {
                    rebuild(
                      () => data = [
                        for (final e in data)
                          (
                            id: e.id,
                            data: {
                              ...e.data,
                              if (e.id == id) 'deletedByCitizen': hidden,
                            },
                          ),
                      ],
                    );
                    await Future<void>.delayed(Duration.zero);
                  },
                  itemBuilder: (context, e, time) => Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(title: Text(e.data['title'] as String)),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await reveal(tester);
      await tester.tap(find.text('Delete').first);
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsNothing);
      rebuild(
        () => data = [
          for (final e in data)
            (
              id: e.id,
              data: {
                ...e.data,
                if (e.id == 'unread') 'deletedByCitizen': false,
              },
            ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsOneWidget);
    },
  );

  testWidgets(
    'only one row is revealed and the accessibility action can open Delete',
    (tester) async {
      await show(tester);
      await reveal(tester);
      await tester.drag(find.text('Old report'), const Offset(-240, 0));
      await tester.pumpAndSettle();
      // The previously opened card returned to its normal horizontal position.
      expect(tester.getTopLeft(find.text('New report')).dx, greaterThan(0));
      expect(tester.getTopLeft(find.text('Old report')).dx, lessThan(0));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.customSemanticsActions?.keys.any(
                    (a) => a.label == 'Show delete action',
                  ) ==
                  true,
        ),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'swipe reveals only; right swipe closes; normal taps remain available',
    (tester) async {
      var taps = 0;
      var writes = 0;
      await show(tester, onTap: () => taps++, write: (_, _) async => writes++);
      await tester.tap(find.text('New report'));
      expect(taps, 1);
      await reveal(tester);
      expect(writes, 0);
      await tester.drag(find.text('New report'), const Offset(240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New report'));
      expect(taps, 2);
      expect(writes, 0);
    },
  );

  testWidgets(
    'Delete hides and updates unread count; Undo restores without marking read',
    (tester) async {
      final writes = <(String, bool)>[];
      await show(tester, write: (id, hidden) async => writes.add((id, hidden)));
      await reveal(tester);
      await tester.tap(find.text('Delete').first);
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsNothing);
      expect(find.text('Unread (0)'), findsOneWidget);
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsOneWidget);
      expect(writes, [('unread', true), ('unread', false)]);
    },
  );

  testWidgets('failed deletion leaves notification visible', (tester) async {
    await show(tester, write: (_, _) async => throw StateError('offline'));
    await reveal(tester);
    await tester.tap(find.text('Delete').first);
    await tester.pumpAndSettle();
    expect(find.text('New report'), findsOneWidget);
    expect(
      find.text('Unable to delete notification. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('UNDO'), findsNothing);
  });

  testWidgets(
    'pending local snapshots do not hide before acknowledgement or flash on failed Undo',
    (tester) async {
      var data = entries();
      var pending = Completer<void>();
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return NotificationInbox(
                  entries: data,
                  setHidden: (id, hidden) async {
                    rebuild(
                      () => data = [
                        for (final e in data)
                          (
                            id: e.id,
                            data: {
                              ...e.data,
                              if (e.id == id) 'deletedByCitizen': hidden,
                            },
                          ),
                      ],
                    );
                    await pending.future;
                  },
                  itemBuilder: (context, e, time) => Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(title: Text(e.data['title'] as String)),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await reveal(tester);
      await tester.tap(find.text('Delete').first);
      await tester.pump();
      expect(find.text('New report'), findsOneWidget);
      expect(find.text('UNDO'), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsNothing);
      pending = Completer<void>();
      await tester.tap(find.text('UNDO'));
      await tester.pump();
      expect(find.text('New report'), findsNothing);
      rebuild(
        () => data = [
          for (final e in data)
            (
              id: e.id,
              data: {...e.data, if (e.id == 'unread') 'deletedByCitizen': true},
            ),
        ],
      );
      pending.completeError(StateError('permission denied'));
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsNothing);
      expect(find.text('RETRY'), findsOneWidget);
    },
  );

  testWidgets('failed Undo stays hidden and offers a working retry', (
    tester,
  ) async {
    var restores = 0;
    await show(
      tester,
      write: (_, hidden) async {
        if (!hidden && restores++ == 0) throw StateError('offline');
      },
    );
    await reveal(tester);
    await tester.tap(find.text('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(find.text('New report'), findsNothing);
    await tester.tap(find.text('RETRY'));
    await tester.pumpAndSettle();
    expect(find.text('New report'), findsOneWidget);
  });

  testWidgets(
    'minute refresh updates labels and dispose cancels timer during pending write',
    (tester) async {
      final completer = Completer<void>();
      final data = entries();
      await show(tester, data: data, write: (_, _) => completer.future);
      expect(find.text('Just now'), findsOneWidget);
      // Flutter's fake timer does not advance DateTime.now(). Make this timestamp
      // one minute older without rebuilding; the periodic tick must repaint it.
      data.first.data['createdAt'] = DateTime.now().subtract(
        const Duration(minutes: 1),
      );
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('1 min ago'), findsOneWidget);
      await reveal(tester);
      await tester.tap(find.text('Delete').first);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      completer.complete();
      await tester.pump(const Duration(minutes: 2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('320px at 200% text scale has no overflow and supports Delete', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await show(tester, scale: 2);
    await reveal(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Delete').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('New report'), findsNothing);
  });
}
