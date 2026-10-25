import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_theme.dart';
import 'package:baranguard/features/reports/widgets/report_card_content.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime.utc(2026, 10, 22, 17, 5);
  for (final entry in [
    ('Pending', 'createdAt', 'Submitted on'),
    ('In Progress', 'inProgressAt', 'In Progress since'),
    ('Resolved', 'resolvedAt', 'Resolved on'),
  ]) {
    test(
      '${entry.$1} displays only the actual status date after Philippine midnight rollover',
      () {
        for (final value in [date, Timestamp.fromDate(date)]) {
          expect(
            reportCardTimestamp(entry.$1, {entry.$2: value}),
            '${entry.$3} Oct 23, 2026',
          );
        }
        for (final invalid in [null, 'bad date', 123]) {
          final data = <String, dynamic>{
            'createdAt': date,
            'updatedAt': date,
            entry.$2: invalid,
          };
          expect(
            reportCardTimestamp(entry.$1, data),
            'Status date unavailable',
          );
        }
      },
    );
  }
  test('unknown status does not invent a timestamp', () {
    expect(
      reportCardTimestamp('Unexpected', {'createdAt': date}),
      'Status date unavailable',
    );
  });

  Widget app(Widget child, {double scale = 1, double dpr = 1}) => MaterialApp(
    theme: AppTheme.lightTheme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale), devicePixelRatio: dpr),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    ),
  );

  Widget content({String status = 'Pending', String? url}) => ReportCardContent(
    category: 'Other Community Safety/Sanitation Concern',
    status: status,
    description:
        'An incident description that needs to wrap on narrow screens.',
    location: 'South City Homes',
    color: AppColors.pending,
    data: {
      'createdAt': date,
      'inProgressAt': date,
      'resolvedAt': date,
      'imageUrl': ?url,
    },
  );

  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(393, 852),
    Size(412, 915),
  ]) {
    final width = size.width;
    for (final scale in [1.0, 2.0]) {
      for (final status in ['Pending', 'In Progress', 'Resolved']) {
        for (final admin in [false, true]) {
          testWidgets(
            '${admin ? 'Admin' : 'Citizen'} $status fits $size scale=$scale with top-right badge/photo',
            (tester) async {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);
              var details = 0, map = 0, update = 0;
              await tester.pumpWidget(
                app(
                  Column(
                    children: [
                      if (admin) const Text('Citizen ABC123'),
                      content(status: status, url: 'invalid-url'),
                      const SizedBox(height: 12),
                      ReportCardActions(
                        details: OutlinedButton.icon(
                          onPressed: () => details++,
                          icon: const Icon(Icons.visibility_outlined, size: 17),
                          label: const Text('Details'),
                        ),
                        map: OutlinedButton.icon(
                          onPressed: () => map++,
                          icon: const Icon(Icons.map_outlined, size: 17),
                          label: const Text('Map'),
                        ),
                        update: !admin
                            ? null
                            : ElevatedButton.icon(
                                onPressed: () => update++,
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: const Text('Update'),
                              ),
                      ),
                    ],
                  ),
                  scale: scale,
                ),
              );
              expect(tester.takeException(), isNull);
              final badge = find.byKey(const ValueKey('report-card-status'));
              final group = find.byKey(
                const ValueKey('report-card-status-photo'),
              );
              final contentRect = tester.getRect(
                find.byType(ReportCardContent),
              );
              final groupRect = tester.getRect(group);
              expect(groupRect.top, closeTo(contentRect.top, 0.01));
              expect(groupRect.right, closeTo(contentRect.right, 0.01));
              if (admin) {
                expect(
                  groupRect.top,
                  greaterThanOrEqualTo(
                    tester.getBottomRight(find.text('Citizen ABC123')).dy,
                  ),
                );
              }
              final categoryRect = tester.getRect(
                find.text('Other Community Safety/Sanitation Concern'),
              );
              if (find
                  .byKey(const ValueKey('report-card-stacked'))
                  .evaluate()
                  .isEmpty) {
                expect(categoryRect.right, lessThanOrEqualTo(groupRect.left));
              } else {
                expect(
                  categoryRect.top,
                  greaterThanOrEqualTo(groupRect.bottom),
                );
              }
              final dateLabel = switch (status) {
                'Pending' => 'Submitted on',
                'In Progress' => 'In Progress since',
                _ => 'Resolved on',
              };
              expect(find.text('$dateLabel Oct 23, 2026'), findsOneWidget);
              expect(find.textContaining(' at '), findsNothing);

              final photo = find.byType(ReportCardThumbnail);
              expect(
                tester.getBottomRight(badge).dx,
                closeTo(tester.getBottomRight(photo).dx, 0.01),
              );
              expect(
                tester.getTopLeft(photo).dy,
                greaterThan(tester.getBottomRight(badge).dy),
              );
              expect(tester.getSize(photo), const Size(84, 84));
              final badgeText = tester.renderObject<RenderParagraph>(
                find.text(status),
              );
              expect(
                badgeText.didExceedMaxLines,
                isFalse,
                reason:
                    'badge width=${badgeText.size.width}, style=${(badgeText.text as TextSpan).style}, scale=${badgeText.textScaler}',
              );
              if (scale == 2 || width == 320) {
                expect(
                  find.byKey(const ValueKey('report-card-stacked')),
                  findsOneWidget,
                );
              }
              if (admin) {
                await tester.ensureVisible(find.text('Update'));
                final updateBox = find.byKey(
                  const ValueKey('report-card-update'),
                );
                expect(
                  tester.getCenter(updateBox).dx,
                  closeTo(width / 2, 0.01),
                );
                expect(
                  tester.getTopLeft(updateBox).dy,
                  greaterThan(tester.getBottomRight(find.text('Details')).dy),
                );
              } else {
                expect(
                  find.byKey(const ValueKey('report-card-update')),
                  findsNothing,
                );
              }
              for (final label in ['Details', 'Map', if (admin) 'Update']) {
                await tester.ensureVisible(find.text(label));
                await tester.tap(find.text(label));
              }
              expect([details, map, update], [1, 1, admin ? 1 : 0]);
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  }

  testWidgets(
    'missing and blank URLs hide thumbnail; missing date is explicit',
    (tester) async {
      for (final url in [null, '', '   ']) {
        await tester.pumpWidget(
          app(
            ReportCardContent(
              category: 'Garbage & Waste',
              status: 'In Progress',
              description: 'Description',
              location: 'Purok 1',
              color: AppColors.inProgress,
              data: {'createdAt': date, 'updatedAt': date, 'imageUrl': url},
            ),
          ),
        );
        expect(find.byType(ReportCardThumbnail), findsNothing);
        expect(find.text('Status date unavailable'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'valid thumbnail URL bounds decoding by DPR and has no tap action',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          app(content(url: 'https://example.test/photo.jpg'), dpr: 3),
        );
        final image = tester.widget<Image>(find.byType(Image));
        final resize = image.image as ResizeImage;
        expect(resize.width, 252);
        expect(resize.height, 252);
        expect(image.fit, BoxFit.cover);
        expect(
          find.ancestor(
            of: find.byType(ReportCardThumbnail),
            matching: find.byType(GestureDetector),
          ),
          findsNothing,
        );
        expect(
          find.ancestor(
            of: find.byType(ReportCardThumbnail),
            matching: find.byType(InkWell),
          ),
          findsNothing,
        );
        // Exercise the real error builder without performing a network request.
        final fallback = image.errorBuilder!(
          tester.element(find.byType(Image)),
          StateError('failed image'),
          null,
        );
        await tester.pumpWidget(app(fallback));
        expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'wide layout remains side by side and optional Update remains absent',
    (tester) async {
      await tester.pumpWidget(
        app(
          Column(
            children: [
              content(),
              ReportCardActions(
                details: TextButton(
                  onPressed: () {},
                  child: const Text('Details'),
                ),
                map: TextButton(onPressed: () {}, child: const Text('Map')),
              ),
            ],
          ),
        ),
      );
      expect(find.byKey(const ValueKey('report-card-stacked')), findsNothing);
      expect(find.byKey(const ValueKey('report-card-update')), findsNothing);
    },
  );
}
