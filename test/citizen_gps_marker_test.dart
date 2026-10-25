import 'dart:async';

import 'package:baranguard/features/map/presentation/screens/map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class _Gps extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Completer<LocationPermission>? permissionResult;
  int active = 0;
  int starts = 0;
  int maximumActive = 0;
  LocationSettings? settings;
  late final positions = StreamController<Position>.broadcast(
    onListen: () {
      starts++;
      active++;
      if (active > maximumActive) maximumActive = active;
    },
    onCancel: () => active--,
  );
  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async =>
      permissionResult == null ? permission : await permissionResult!.future;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    settings = locationSettings;
    return positions.stream;
  }
}

Position position(double latitude, double longitude) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: DateTime.now(),
  accuracy: 12,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  late _Gps gps;
  late GeolocatorPlatform original;
  setUp(() {
    original = GeolocatorPlatform.instance;
    gps = _Gps();
    GeolocatorPlatform.instance = gps;
  });
  tearDown(() async {
    GeolocatorPlatform.instance = original;
    await gps.positions.close();
  });

  Widget map({
    Position? initial,
    MapController? controller,
    VoidCallback? onReport,
    bool visible = true,
    bool controls = false,
    double scale = 1,
  }) => MaterialApp(
    home: Scaffold(
      bottomNavigationBar: controls
          ? TextButton(onPressed: () {}, child: const Text('Bottom navigation'))
          : null,
      body: TickerMode(
        enabled: visible,
        child: FlutterMap(
          mapController: controller,
          options: const MapOptions(
            initialCenter: LatLng(14.3, 121.07),
            initialZoom: 16,
          ),
          children: [
            if (onReport != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: const LatLng(14.3, 121.07),
                    width: 48,
                    height: 48,
                    child: IconButton(
                      onPressed: onReport,
                      tooltip: 'Report',
                      icon: const Icon(Icons.place),
                    ),
                  ),
                ],
              ),
            MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: CitizenGpsMarkerLayer(initialPosition: initial),
            ),
            if (controls)
              Positioned(
                top: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () {},
                      child: const Text('Map legend'),
                    ),
                    const SizedBox(
                      width: 230,
                      child: Material(
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: CitizenGpsLegendEntry(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  MarkerLayer layer(WidgetTester tester) =>
      tester.widgetList<MarkerLayer>(find.byType(MarkerLayer)).last;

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

  testWidgets('default/report-focused camera is never a GPS marker', (
    tester,
  ) async {
    await tester.pumpWidget(map());
    await tester.pumpAndSettle();
    expect(layer(tester).markers, isEmpty);
    final touch = await tester.startGesture(const Offset(80, 250));
    await tester.pump();
    expect(layer(tester).markers, isEmpty);
    await touch.up();
    expect(gps.starts, 1);
    expect(gps.settings!.accuracy, LocationAccuracy.medium);
    expect(gps.settings!.distanceFilter, 10);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets(
    'touch hold drag release and cancellation control visibility only',
    (tester) async {
      await tester.pumpWidget(map(initial: position(14.3, 121.07)));
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
      final touch = await tester.startGesture(const Offset(80, 250));
      await tester.pump();
      expect(layer(tester).markers, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      expect(layer(tester).markers, hasLength(1));
      await touch.moveBy(const Offset(40, 20));
      await tester.pump();
      expect(layer(tester).markers, hasLength(1));
      await touch.up();
      await tester.pump();
      expect(layer(tester).markers, isEmpty);
      expect(gps.active, 1);
      expect(gps.starts, 1);
      gps.positions.add(position(14.302, 121.072));
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
      final next = await tester.startGesture(const Offset(80, 250));
      await tester.pump();
      expect(layer(tester).markers.single.point, const LatLng(14.302, 121.072));
      await next.cancel();
      await tester.pump();
      expect(layer(tester).markers, isEmpty);
      expect(gps.starts, 1);
    },
  );

  testWidgets(
    'pinch remains visible until both pointers release and zoom works',
    (tester) async {
      final controller = MapController();
      await tester.pumpWidget(
        map(initial: position(14.3, 121.07), controller: controller),
      );
      await tester.pumpAndSettle();
      final first = await tester.startGesture(
        const Offset(120, 250),
        pointer: 1,
      );
      final second = await tester.startGesture(
        const Offset(220, 250),
        pointer: 2,
      );
      await tester.pump();
      expect(layer(tester).markers, hasLength(1));
      final zoom = controller.camera.zoom;
      await first.moveTo(const Offset(80, 250));
      await second.moveTo(const Offset(260, 250));
      await tester.pump();
      await first.moveTo(const Offset(60, 250));
      await second.moveTo(const Offset(280, 250));
      await tester.pump();
      expect(controller.camera.zoom, isNot(zoom));
      await first.up();
      await tester.pump();
      expect(layer(tester).markers, hasLength(1));
      await second.up();
      await tester.pump();
      expect(layer(tester).markers, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    'legend bottom navigation mouse hover and dialogs do not show GPS',
    (tester) async {
      await tester.pumpWidget(
        map(initial: position(14.3, 121.07), controls: true),
      );
      await tester.pumpAndSettle();
      for (final label in [
        'Map legend',
        'Your Current Location',
        'Visible while touching the map',
        'Bottom navigation',
      ]) {
        final touch = await tester.startGesture(
          tester.getCenter(find.text(label)),
        );
        await tester.pump();
        expect(layer(tester).markers, isEmpty);
        await touch.up();
        await tester.pumpAndSettle();
      }
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(80, 250));
      await tester.pump();
      expect(layer(tester).markers, isEmpty);
      await mouse.removePointer();
      showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (_) => const AlertDialog(content: Text('Test dialog')),
      );
      await tester.pumpAndSettle();
      final touch = await tester.startGesture(
        tester.getCenter(find.text('Test dialog')),
      );
      await tester.pump();
      expect(layer(tester).markers, isEmpty);
      await touch.up();
    },
  );

  testWidgets(
    'background and hidden route clear touches and resume stays hidden',
    (tester) async {
      await tester.pumpWidget(map(initial: position(14.3, 121.07)));
      await tester.pumpAndSettle();
      final touch = await tester.startGesture(const Offset(80, 250));
      await tester.pump();
      expect(layer(tester).markers, hasLength(1));
      background(tester);
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
      resume(tester);
      await tester.pumpAndSettle();
      gps.positions.add(position(14.3, 121.07));
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
      await touch.up();
      final next = await tester.startGesture(const Offset(80, 250));
      await tester.pump();
      expect(layer(tester).markers, hasLength(1));
      await tester.pumpWidget(map(visible: false));
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
      await next.cancel();
      await tester.pumpWidget(map());
      await tester.pumpAndSettle();
      gps.positions.add(position(14.3, 121.07));
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
    },
  );

  testWidgets('report tap opens details through the visible GPS marker', (
    tester,
  ) async {
    await tester.pumpWidget(
      map(
        initial: position(14.3, 121.07),
        onReport: () {
          showDialog<void>(
            context: tester.element(find.byType(Scaffold)),
            builder: (_) => const AlertDialog(title: Text('Report details')),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    final touch = await tester.startGesture(
      tester.getCenter(find.byTooltip('Report')),
    );
    await tester.pump();
    expect(layer(tester).markers, hasLength(1));
    await touch.up();
    await tester.pumpAndSettle();
    expect(find.text('Report details'), findsOneWidget);
    expect(layer(tester).markers, isEmpty);
  });

  testWidgets(
    'genuine initial position is reused and stream movement leaves camera unchanged',
    (tester) async {
      final controller = MapController();
      await tester.pumpWidget(
        map(initial: position(14.301, 121.071), controller: controller),
      );
      await tester.pumpAndSettle();
      expect(layer(tester).markers, isEmpty);
      final touch = await tester.startGesture(const Offset(80, 250));
      await tester.pump();
      expect(layer(tester).markers.single.point, const LatLng(14.301, 121.071));
      final center = controller.camera.center;
      final zoom = controller.camera.zoom;
      gps.positions.add(position(14.302, 121.072));
      await tester.pumpAndSettle();
      expect(layer(tester).markers.single.point, const LatLng(14.302, 121.072));
      expect(controller.camera.center, center);
      expect(controller.camera.zoom, zoom);
      final widget = layer(tester);
      gps.positions.add(position(14.302001, 121.072001));
      await tester.pumpAndSettle();
      expect(layer(tester), same(widget));
      gps.positions.add(position(double.nan, 181));
      await tester.pumpAndSettle();
      expect(layer(tester), same(widget));
      await touch.up();
      await tester.pump();
      expect(layer(tester).markers, isEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  for (final denied in [
    LocationPermission.denied,
    LocationPermission.deniedForever,
  ]) {
    testWidgets('$denied never starts tracking or displays a fake marker', (
      tester,
    ) async {
      gps.permission = denied;
      await tester.pumpWidget(map());
      await tester.pumpAndSettle();
      expect(gps.starts, 0);
      expect(layer(tester).markers, isEmpty);
    });
  }
  testWidgets('disabled services omit marker without starting tracking', (
    tester,
  ) async {
    gps.enabled = false;
    await tester.pumpWidget(map());
    await tester.pumpAndSettle();
    expect(gps.starts, 0);
    expect(layer(tester).markers, isEmpty);
  });

  testWidgets(
    'rebuilds, lifecycle, route visibility, and disposal keep one subscription',
    (tester) async {
      await tester.pumpWidget(map());
      await tester.pumpAndSettle();
      await tester.pumpWidget(map());
      await tester.pumpAndSettle();
      expect(gps.starts, 1);
      for (var i = 0; i < 3; i++) {
        background(tester);
        await tester.pumpAndSettle();
        expect(gps.active, 0);
        resume(tester);
        await tester.pumpAndSettle();
        expect(gps.active, 1);
      }
      expect(gps.maximumActive, 1);
      await tester.pumpWidget(map(visible: false));
      await tester.pumpAndSettle();
      expect(gps.active, 0);
      await tester.pumpWidget(map(visible: true));
      await tester.pumpAndSettle();
      expect(gps.active, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(gps.active, 0);
    },
  );

  testWidgets('background during permission check prevents late subscription', (
    tester,
  ) async {
    gps.permissionResult = Completer<LocationPermission>();
    await tester.pumpWidget(map());
    await tester.pumpAndSettle();
    background(tester);
    gps.permissionResult!.complete(LocationPermission.whileInUse);
    await tester.pumpAndSettle();
    expect(gps.starts, 0);
    resume(tester);
    await tester.pumpAndSettle();
    expect(gps.active, 1);
  });

  testWidgets('stream error hides marker and resume can recover', (
    tester,
  ) async {
    await tester.pumpWidget(map());
    await tester.pumpAndSettle();
    gps.positions.add(position(14.3, 121.07));
    await tester.pumpAndSettle();
    gps.positions.addError(StateError('GPS unavailable'));
    await tester.pumpAndSettle();
    expect(layer(tester).markers, isEmpty);
    expect(gps.active, 0);
    expect(tester.takeException(), isNull);
    background(tester);
    resume(tester);
    await tester.pumpAndSettle();
    gps.positions.add(position(14.301, 121.071));
    await tester.pumpAndSettle();
    expect(layer(tester).markers, isEmpty);
    final touch = await tester.startGesture(const Offset(80, 250));
    await tester.pump();
    expect(layer(tester).markers, hasLength(1));
    await touch.up();
    await tester.pump(const Duration(milliseconds: 300));
  });

  for (final width in [320.0, 393.0]) {
    testWidgets(
      'overlay preserves report taps and gestures at $width with large text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 568);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var taps = 0;
        final controller = MapController();
        await tester.pumpWidget(
          map(controller: controller, onReport: () => taps++, scale: 2),
        );
        await tester.pumpAndSettle();
        gps.positions.add(position(14.3, 121.07));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Report'));
        expect(taps, 1);
        final before = controller.camera.center;
        await tester.drag(find.byType(FlutterMap), const Offset(50, 30));
        await tester.pumpAndSettle();
        expect(controller.camera.center, isNot(before));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        controller.dispose();
      },
    );
  }
}
