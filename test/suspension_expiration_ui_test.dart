import 'package:baranguard/features/notifications/notification_model.dart';
import 'package:baranguard/features/notifications/screens/notification_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 393.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'expiration details width=$width scale=$scale has no report or manual-lift content',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 568);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          final notification = NotificationModel.fromMap({
            'notificationId': 'reportingSuspensionExpired_citizen_1',
            'userId': 'citizen',
            'type': 'reportingSuspensionExpired',
            'title': 'Reporting Access Restored',
            'message':
                'Your temporary reporting suspension has ended. You can now submit reports again.',
            'suspensionNumber': 1,
            'createdAt': DateTime.now(),
            'isRead': false,
          });
          expect(notification.reportId, isNull);
          expect(notification.liftedAt, isNull);
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => SuspensionExpirationNotificationDetails(
                        notification: notification,
                      ),
                    ),
                    child: const Text('Open notification'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open notification'));
          await tester.pumpAndSettle();
          expect(find.text('Reporting Access Restored'), findsOneWidget);
          expect(find.text(notification.message), findsOneWidget);
          expect(find.text('Pending'), findsNothing);
          expect(find.text('Lifted'), findsNothing);
          expect(find.text('Report Details'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        },
      );
    }
  }
}
