import 'package:baranguard/features/admin/presentation/screens/admin_map_screen.dart';
import 'package:baranguard/features/map/presentation/widgets/sto_tomas_boundary_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Polygon> polygons;
  setUpAll(() async {
    polygons = StoTomasBoundaryLayer.parseGeoJson(
      await rootBundle.loadString(StoTomasBoundaryLayer.assetPath),
    );
  });
  test(
    'normal initial center matches the actual GeoJSON geographic bounds',
    () async {
      final bounds = LatLngBounds.fromPoints(
        polygons.expand((polygon) => polygon.points).toList(),
      );
      final options = AdminMapScreen.initialCameraOptions();
      expect(options.initialCenter, bounds.center);
      expect(options.initialCameraFit, isNotNull);
      expect(options.minZoom, 12.5);
      expect(options.maxZoom, 20);
    },
  );

  for (final size in [const Size(320, 480), const Size(393, 740)]) {
    testWidgets(
      'normal opening fits boundary and permits manual interaction at $size',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final controller = MapController();
        var taps = 0;
        Widget map() => MaterialApp(
          home: FlutterMap(
            mapController: controller,
            options: AdminMapScreen.initialCameraOptions(),
            children: [
              const StoTomasBoundaryLayer(),
              MarkerLayer(
                markers: [
                  Marker(
                    point: AdminMapScreen.initialCameraOptions().initialCenter,
                    width: 48,
                    height: 48,
                    child: Material(
                      child: IconButton(
                        onPressed: () => taps++,
                        tooltip: 'Report',
                        icon: const Icon(Icons.place),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
        await tester.pumpWidget(map());
        await tester.pumpAndSettle();
        final zoom = controller.camera.zoom;
        expect(zoom, inInclusiveRange(12.5, 15));
        for (final point in polygons.expand((polygon) => polygon.points)) {
          final pixel = controller.camera.latLngToScreenOffset(point);
          expect(pixel.dx, inInclusiveRange(23.9, size.width - 23.9));
          expect(pixel.dy, inInclusiveRange(23.9, size.height - 23.9));
        }
        await tester.tap(find.byTooltip('Report'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(taps, 1);
        final initialCenter = controller.camera.center;
        await tester.drag(find.byType(FlutterMap), const Offset(40, 30));
        await tester.pumpAndSettle();
        expect(controller.camera.center, isNot(initialCenter));
        final moved = const LatLng(14.31, 121.075);
        controller.move(moved, zoom + 0.1);
        await tester.pumpAndSettle();
        await tester.pumpWidget(map());
        await tester.pumpAndSettle();
        expect(controller.camera.center, moved);
        expect(controller.camera.zoom, closeTo(zoom + 0.1, 0.001));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        controller.dispose();
      },
    );
  }

  testWidgets(
    'report-focused opening preserves report coordinate and zoom 18',
    (tester) async {
      const report = LatLng(14.32, 121.08);
      final options = AdminMapScreen.initialCameraOptions(
        latitude: report.latitude,
        longitude: report.longitude,
      );
      expect(options.initialCameraFit, isNull);
      final controller = MapController();
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            mapController: controller,
            options: options,
            children: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.camera.center, report);
      expect(controller.camera.zoom, 18);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
