import 'package:baranguard/features/map/presentation/screens/map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [200.0, 230.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('GPS legend icon and text fit width=$width scale=$scale', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: const CitizenGpsLegendEntry(),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('Your Current Location'), findsOneWidget);
        expect(find.text('Visible while touching the map'), findsOneWidget);
        final icon = tester.widget<Icon>(find.byIcon(Icons.person));
        expect(icon.color, Colors.white);
        expect(icon.size, 20);
        final container = tester.widget<Container>(
          find
              .ancestor(
                of: find.byIcon(Icons.person),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.color, const Color(0xFF2563EB));
        expect(decoration.shape, BoxShape.circle);
        final border = decoration.border! as Border;
        expect(border.top.color, Colors.white);
        expect(border.top.width, 2);
        expect(
          find.descendant(
            of: find.byType(CitizenGpsLegendEntry),
            matching: find.byType(GestureDetector),
          ),
          findsNothing,
        );
        await tester.tap(find.text('Your Current Location'));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
