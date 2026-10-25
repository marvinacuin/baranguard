import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:baranguard/features/admin/presentation/screens/admin_map_screen.dart';
import 'package:baranguard/features/reports/widgets/report_heatmap_rendering_adapter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_heatmap_fix/flutter_map_heatmap_fix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Future<Uint8List> pixels(ImageProvider image) async {
  final done = Completer<ImageInfo>();
  final stream = image.resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (info, _) => done.complete(info),
    onError: (Object e, StackTrace? s) => done.completeError(e, s),
  );
  stream.addListener(listener);
  try {
    final info = await done.future.timeout(const Duration(seconds: 20));
    final bytes = await info.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    return Uint8List.fromList(
      bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  } finally {
    stream.removeListener(listener);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HeatMapOptions options() => HeatMapOptions(
    radius: 50,
    minOpacity: .25,
    blurFactor: .8,
    gradient: {.25: Colors.green, .60: Colors.yellow, 1: Colors.red},
  );
  const crs = Epsg3857();
  const center = LatLng(14.315, 121.072);
  for (final zoom in [12, 13, 15, 17, 18, 19]) {
    for (final edge in [false, true]) {
      test('pixel preservation z=$zoom edge=$edge', () async {
        final p = crs.latLngToOffset(center, zoom.toDouble());
        final x = (p.dx / 256).floor(), y = (p.dy / 256).floor();
        final point = crs.offsetToLatLng(
          Offset(x * 256 + (edge ? 255 : 128), y * 256 + 128),
          zoom.toDouble(),
        );
        final data = InMemoryHeatMapDataSource(
          data: [WeightedLatLng(point, 1), WeightedLatLng(point, 1)],
        );
        final config = options();
        final baseline = HeatMapTilesProvider(
          dataSource: data,
          heatMapOptions: config,
        );
        final adapted = ReportHeatmapTilesProvider(
          dataSource: data,
          heatMapOptions: config,
        );
        final tile = TileCoordinates(x, y, zoom);
        final a = await pixels(baseline.getImage(tile, TileLayer(maxZoom: 18)));
        final b = await pixels(adapted.getImage(tile, TileLayer(maxZoom: 20)));
        expect(
          b,
          orderedEquals(a),
          reason: 'RGBA tolerance: zero byte difference',
        );
        var visible = 0;
        for (var i = 3; i < b.length; i += 4) {
          if (b[i] > 0) visible++;
        }
        expect(visible, greaterThan(0));
        final empty = await pixels(
          adapted.getImage(
            TileCoordinates(x + 20, y + 20, zoom),
            TileLayer(maxZoom: 20),
          ),
        );
        for (var i = 3; i < empty.length; i += 4) {
          expect(empty[i], 0);
        }
        expect(identical(adapted.dataSource, data), isTrue);
        expect(identical(adapted.heatMapOptions, config), isTrue);
      });
    }
  }
  test('Citizen production zoom configuration preserves its initial zoom', () {
    final source = File(
      'lib/features/map/presentation/screens/map_screen.dart',
    ).readAsStringSync();
    expect(source, contains('minZoom: 12.5'));
    expect(source, contains('maxZoom: 20.0'));
    expect(source, contains('? 18'));
    expect(source, contains(': 16'));
  });
  testWidgets(
    'camera clamps zoom and adapter remains mounted through fractional transitions',
    (tester) async {
      final controller = MapController();
      final data = InMemoryHeatMapDataSource(data: [WeightedLatLng(center, 1)]);
      final config = options();
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            mapController: controller,
            options: AdminMapScreen.initialCameraOptions(
              latitude: center.latitude,
              longitude: center.longitude,
            ),
            children: [
              ReportHeatmapRenderingAdapter(
                heatMapOptions: config,
                heatMapDataSource: data,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final layer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(layer.maxZoom, 20);
      expect(layer.maxNativeZoom, 19);
      expect(layer.tileDimension, 256);
      expect(layer.tileDisplay, isA<TileDisplay>());
      expect(
        tester.widget<Opacity>(find.byType(Opacity).first).opacity,
        config.layerOpacity,
      );
      for (final zoom in [
        12.5,
        12.75,
        15.5,
        18.0,
        18.5,
        19.0,
        19.5,
        20.0,
        21.0,
        10.0,
        19.0,
      ]) {
        controller.move(center, zoom);
        await tester.pump();
        expect(controller.camera.zoom, zoom.clamp(12.5, 20));
        expect(find.byType(ReportHeatmapRenderingAdapter), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      controller.move(center, 20);
      for (var attempt = 0; attempt < 20; attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        if (tester
            .widgetList<RawImage>(find.byType(RawImage))
            .any((image) => image.image != null)) {
          break;
        }
      }
      await tester.pumpAndSettle();
      final images = tester
          .widgetList<RawImage>(find.byType(RawImage))
          .where((image) => image.image != null)
          .toList();
      expect(
        images,
        isNotEmpty,
        reason: 'Heat tiles must load at camera zoom 20',
      );
      var visibleHeatPixels = 0;
      for (final image in images) {
        final bytes = await tester.runAsync(
          () => image.image!.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        for (var i = 3; i < bytes!.lengthInBytes; i += 4) {
          if (bytes.getUint8(i) > 0) visibleHeatPixels++;
        }
      }
      expect(visibleHeatPixels, greaterThan(0));
      expect(controller.camera.zoom, 20);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}
