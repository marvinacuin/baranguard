import 'dart:convert';

import 'package:baranguard/features/map/presentation/widgets/sto_tomas_boundary_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

class _BoundaryBundle extends CachingAssetBundle {
  _BoundaryBundle(this.source);
  final String? source;
  int loads = 0;

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    expect(key, StoTomasBoundaryLayer.assetPath);
    loads++;
    if (source == null) throw FlutterError('Missing test asset');
    return source!;
  }

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    Uint8List.fromList(utf8.encode(await loadString(key))),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String source;
  late Map<String, dynamic> document;

  setUpAll(() async {
    source = await rootBundle.loadString(StoTomasBoundaryLayer.assetPath);
    document = jsonDecode(source) as Map<String, dynamic>;
  });

  test('preserves every asset coordinate and hole, with required styling', () {
    final polygons = StoTomasBoundaryLayer.parseGeoJson(source);
    final coordinates =
        document['features'][0]['geometry']['coordinates'] as List;
    expect(polygons, hasLength(1));
    final rings = [polygons.single.points, ...polygons.single.holePointsList!];
    expect(rings, hasLength(coordinates.length));
    for (var ring = 0; ring < rings.length; ring++) {
      expect(rings[ring], hasLength(coordinates[ring].length));
      for (var point = 0; point < rings[ring].length; point++) {
        expect(rings[ring][point].longitude, coordinates[ring][point][0]);
        expect(rings[ring][point].latitude, coordinates[ring][point][1]);
      }
    }
    expect(polygons.single.borderColor, const Color(0xFFDC2626));
    expect(polygons.single.borderStrokeWidth, 3);
    expect(polygons.single.color!.a, 0.0);
    expect(polygons.single.disableHolesBorder, isFalse);
  });

  test(
    'supports MultiPolygon using only coordinates from the existing asset',
    () {
      final copy = jsonDecode(source) as Map<String, dynamic>;
      final geometry = copy['features'][0]['geometry'] as Map<String, dynamic>;
      geometry['type'] = 'MultiPolygon';
      geometry['coordinates'] = [geometry['coordinates']];
      final polygons = StoTomasBoundaryLayer.parseGeoJson(jsonEncode(copy));
      final original = StoTomasBoundaryLayer.parseGeoJson(source).single;
      expect(polygons.single.points, original.points);
      expect(polygons.single.holePointsList, original.holePointsList);
    },
  );

  test('rejects malformed geometry and unclosed rings', () {
    for (final invalid in [
      '',
      '{}',
      '{"type":"FeatureCollection","features":[]}',
    ]) {
      expect(
        () => StoTomasBoundaryLayer.parseGeoJson(invalid),
        throwsFormatException,
      );
    }
    final copy = jsonDecode(source) as Map<String, dynamic>;
    (copy['features'][0]['geometry']['coordinates'][0] as List).removeLast();
    expect(
      () => StoTomasBoundaryLayer.parseGeoJson(jsonEncode(copy)),
      throwsFormatException,
    );
  });

  for (final value in <String?>[null, 'invalid JSON', '{}']) {
    testWidgets('missing/invalid asset is nonfatal: $value', (tester) async {
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _BoundaryBundle(value),
          child: const MaterialApp(
            home: Scaffold(body: StoTomasBoundaryLayer()),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(PolygonLayer), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'both instances share one load and retain map interaction at zooms',
    (tester) async {
      final bundle = _BoundaryBundle(source);
      final controller = MapController();
      final location = StoTomasBoundaryLayer.parseGeoJson(
        source,
      ).single.points.first;
      var markerTaps = 0;
      var mapTaps = 0;
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: bundle,
          child: MaterialApp(
            home: Scaffold(
              body: FlutterMap(
                mapController: controller,
                options: MapOptions(
                  initialCenter: location,
                  initialZoom: 15,
                  onTap: (_, _) => mapTaps++,
                ),
                children: [
                  const StoTomasBoundaryLayer(),
                  const StoTomasBoundaryLayer(),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: location,
                        width: 48,
                        height: 48,
                        child: IconButton(
                          tooltip: 'Test report',
                          onPressed: () => markerTaps++,
                          icon: const Icon(Icons.place),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final zoom in [11.0, 15.0, 18.0]) {
        controller.move(location, zoom);
        await tester.pumpAndSettle();
        final layers = tester
            .widgetList<PolygonLayer>(find.byType(PolygonLayer))
            .toList();
        expect(layers, hasLength(2));
        expect(identical(layers[0].polygons, layers[1].polygons), isTrue);
        expect(layers.first.simplificationTolerance, 0);
        expect(controller.camera.zoom, zoom);
        await tester.tap(find.byTooltip('Test report'));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(markerTaps, 3);
      await tester.tapAt(const Offset(100, 100));
      await tester.pumpAndSettle();
      expect(mapTaps, 1);
      final before = controller.camera.center;
      await tester.drag(find.byType(FlutterMap), const Offset(50, 30));
      await tester.pumpAndSettle();
      expect(controller.camera.center, isNot(before));
      expect(bundle.loads, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}
