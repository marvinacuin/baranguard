import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:permission_handler/permission_handler.dart' as permissions;

import 'package:baranguard/features/reports/services/report_service.dart';
import 'package:baranguard/features/reports/widgets/report_heatmap.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';
import 'package:baranguard/core/services/connectivity_service.dart';
import 'package:baranguard/core/theme/app_colors.dart';
import 'package:baranguard/core/theme/app_radii.dart';
import '../widgets/sto_tomas_boundary_layer.dart';

enum _MapLocationState {
  checking,
  ready,
  serviceDisabled,
  permissionDenied,
  locationError,
}

class _CitizenGpsIcon extends StatelessWidget {
  const _CitizenGpsIcon();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: const Color(0xFF2563EB),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: const Icon(Icons.person, color: Colors.white, size: 20),
  );
}

@visibleForTesting
class CitizenGpsLegendEntry extends StatelessWidget {
  const CitizenGpsLegendEntry({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _CitizenGpsIcon(),
      SizedBox(width: 6),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your Current Location', style: TextStyle(fontSize: 12)),
            SizedBox(height: 3),
            Text(
              'Visible while touching the map',
              style: TextStyle(fontSize: 10, color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Device-only overlay. It never changes the map camera or writes location data.
@visibleForTesting
class CitizenGpsMarkerLayer extends StatefulWidget {
  const CitizenGpsMarkerLayer({this.initialPosition, super.key});

  final Position? initialPosition;

  static bool validPosition(Position position) =>
      position.latitude.isFinite &&
      position.longitude.isFinite &&
      position.latitude >= -90 &&
      position.latitude <= 90 &&
      position.longitude >= -180 &&
      position.longitude <= 180;

  @override
  State<CitizenGpsMarkerLayer> createState() => _CitizenGpsMarkerLayerState();
}

class _CitizenGpsMarkerLayerState extends State<CitizenGpsMarkerLayer>
    with WidgetsBindingObserver {
  StreamSubscription<Position>? _subscription;
  Future<void> _cancellation = Future.value();
  Position? _position;
  int _generation = 0;
  bool _visible = true;
  final Set<int> _touchPointers = {};

  void _touchDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch || !_foreground || !_visible) {
      return;
    }
    final wasEmpty = _touchPointers.isEmpty;
    if (_touchPointers.add(event.pointer) && wasEmpty) setState(() {});
  }

  void _touchEnd(PointerEvent event) {
    if (_touchPointers.remove(event.pointer) && _touchPointers.isEmpty) {
      setState(() {});
    }
  }

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initial = widget.initialPosition;
    if (initial != null &&
        CitizenGpsMarkerLayer.validPosition(initial) &&
        _foreground) {
      _position = initial;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (_visible != visible || _generation == 0) {
      _visible = visible;
      if (_visible && _foreground) {
        _start();
      } else {
        _stop();
      }
    }
  }

  void _stop({bool clear = true}) {
    final hadTouches = _touchPointers.isNotEmpty;
    _touchPointers.clear();
    _generation++;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      _cancellation = _cancellation
          .then((_) => subscription.cancel())
          .catchError((Object error) {
            debugPrint('GPS stream cancellation failed: $error');
          });
    }
    if (clear && mounted && (_position != null || hadTouches)) {
      setState(() => _position = null);
    }
  }

  Future<void> _start() async {
    _stop(clear: false);
    final generation = _generation;
    bool current() =>
        mounted && _visible && _foreground && generation == _generation;
    try {
      await _cancellation;
      if (!current()) return;
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!current()) return;
      final permission = await Geolocator.checkPermission();
      if (!current()) return;
      if (!enabled ||
          (permission != LocationPermission.whileInUse &&
              permission != LocationPermission.always)) {
        if (_position != null) setState(() => _position = null);
        return;
      }
      _subscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              distanceFilter: 10,
            ),
          ).listen(
            (position) {
              if (!current() ||
                  !CitizenGpsMarkerLayer.validPosition(position)) {
                return;
              }
              final previous = _position;
              if (previous != null &&
                  Geolocator.distanceBetween(
                        previous.latitude,
                        previous.longitude,
                        position.latitude,
                        position.longitude,
                      ) <
                      5) {
                return;
              }
              setState(() => _position = position);
            },
            onError: (Object error) {
              if (!current()) return;
              debugPrint('GPS stream unavailable: $error');
              _stop();
            },
            onDone: () {
              if (current()) _stop();
            },
          );
    } catch (error) {
      if (!current()) return;
      debugPrint('GPS tracking unavailable: $error');
      _stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _visible) {
      _start();
    } else {
      _stop();
    }
  }

  @override
  void dispose() {
    _stop(clear: false);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    // Adds raw pointer observation without taking taps from layers below.
    // Legends/controls are above this sibling and retain their own hit tests.
    behavior: HitTestBehavior.translucent,
    onPointerDown: _touchDown,
    onPointerUp: _touchEnd,
    onPointerCancel: _touchEnd,
    child: IgnorePointer(
      child: MarkerLayer(
        markers: [
          if (_touchPointers.isNotEmpty && _position != null)
            Marker(
              point: LatLng(_position!.latitude, _position!.longitude),
              width: 32,
              height: 32,
              child: Semantics(
                label: 'Your current GPS location',
                child: const _CitizenGpsIcon(),
              ),
            ),
        ],
      ),
    ),
  );
}

class MapScreen extends StatefulWidget {
  final double? latitude;
  final double? longitude;
  final bool showAppBar;

  const MapScreen({
    super.key,
    this.latitude,
    this.longitude,
    this.showAppBar = true,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();

  final ReportService _reportService = ReportService();
  int _markerStreamRevision = 0;
  bool _isRetryingMarkers = false;
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  NetworkStatus _lastNetworkStatus = NetworkStatus.checking;
  _MapLocationState _locationState = _MapLocationState.checking;
  bool _isCheckingLocation = false;
  bool _isMapLegendExpanded = true;

  Future<void> _retryMarkers() async {
    if (_isRetryingMarkers) return;

    setState(() {
      _isRetryingMarkers = true;
    });

    try {
      final status = await _connectivityService.refresh();
      if (mounted && status == NetworkStatus.online) {
        setState(() {
          _markerStreamRevision++;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRetryingMarkers = false;
        });
      }
    }
  }

  void _handleNetworkChange() {
    if (!mounted) return;
    final status = _connectivityService.status;
    final becameOnline =
        status == NetworkStatus.online &&
        _lastNetworkStatus != NetworkStatus.online;
    _lastNetworkStatus = status;
    setState(() {
      if (becameOnline && !_isRetryingMarkers) {
        _markerStreamRevision++;
      }
    });
  }

  void _finishMarkerRetry() {
    if (!_isRetryingMarkers) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isRetryingMarkers) {
        setState(() {
          _isRetryingMarkers = false;
        });
      }
    });
  }

  Widget _mapStatusOverlay({required Widget child}) {
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _markerLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _heatmapLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.4),
                blurRadius: 5,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _mapLegend() {
    return Positioned(
      left: 16,
      right: 16,
      top: 16,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadii.medium),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                      onTap: () => setState(
                        () => _isMapLegendExpanded = !_isMapLegendExpanded,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                "MAP LEGEND",
                                style: TextStyle(
                                  color: AppColors.primaryDark,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Icon(
                              _isMapLegendExpanded
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              color: AppColors.primaryDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeInOut,
                    child: _isMapLegendExpanded
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Divider(height: 1, color: AppColors.border),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      "REPORT STATUS (Markers)",
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.secondaryText,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    _markerLegendItem(
                                      AppColors.pending,
                                      "Pending",
                                    ),
                                    const SizedBox(height: 5),
                                    _markerLegendItem(
                                      AppColors.inProgress,
                                      "In Progress",
                                    ),
                                    const SizedBox(height: 10),
                                    const Divider(
                                      height: 1,
                                      color: AppColors.border,
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      "REPORT CONCENTRATION (Heatmap)",
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.secondaryText,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 6,
                                      children: [
                                        _heatmapLegendItem(Colors.green, "Low"),
                                        _heatmapLegendItem(
                                          Colors.yellow,
                                          "Moderate",
                                        ),
                                        _heatmapLegendItem(Colors.red, "High"),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    const CitizenGpsLegendEntry(),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _offlineMapOverlay() {
    return _mapStatusOverlay(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.wifi_off, color: Colors.red),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "You're offline",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 3),
                    Text(
                      "Map and report locations require an internet connection.",
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _isRetryingMarkers ? null : _retryMarkers,
              icon: _isRetryingMarkers
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_isRetryingMarkers ? "Retrying..." : "Retry"),
            ),
          ),
        ],
      ),
    );
  }

  // =========================
  // CURRENT LOCATION
  // =========================
  //
  // Default location:
  // Sto. Tomas, Biñan, Laguna
  //
  // This will be replaced with
  // the user's actual GPS location
  // when available.
  // =========================

  LatLng _currentLocation = const LatLng(14.3306, 121.0889);
  Position? _initialGpsPosition;

  Future<void> _showLocationPermissionSettingsDialog() async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Location Permission Required"),
        content: const Text(
          "Location access is disabled. Please enable Location permission in your device settings so BARANGUARD can access your current location.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await permissions.openAppSettings();
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  // =========================
  // GET CURRENT LOCATION
  // =========================

  Future<void> getCurrentLocation() async {
    if (_isCheckingLocation) return;

    setState(() {
      _isCheckingLocation = true;
      _locationState = _MapLocationState.checking;
    });

    try {
      // =========================
      // CHECK LOCATION SERVICE
      // =========================

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return;

      if (!serviceEnabled) {
        setState(() {
          _locationState = _MapLocationState.serviceDisabled;
        });
        return;
      }

      // =========================
      // CHECK LOCATION PERMISSION
      // =========================

      var permission = await permissions.Permission.locationWhenInUse.status;
      if (!mounted) return;

      if (permission.isPermanentlyDenied) {
        setState(() {
          _locationState = _MapLocationState.permissionDenied;
        });
        await _showLocationPermissionSettingsDialog();
        return;
      }

      if (permission.isDenied) {
        permission = await permissions.Permission.locationWhenInUse.request();
        if (!mounted) return;

        if (permission.isPermanentlyDenied) {
          setState(() {
            _locationState = _MapLocationState.permissionDenied;
          });
          await _showLocationPermissionSettingsDialog();
          return;
        }

        if (!permission.isGranted) {
          setState(() {
            _locationState = _MapLocationState.permissionDenied;
          });
          return;
        }
      }

      if (!permission.isGranted) {
        setState(() {
          _locationState = _MapLocationState.permissionDenied;
        });
        return;
      }

      if (widget.latitude != null && widget.longitude != null) {
        setState(() {
          _locationState = _MapLocationState.ready;
        });
        return;
      }

      // =========================
      // GET GPS POSITION
      // =========================

      final position = await Geolocator.getCurrentPosition();

      if (!mounted) return;

      if (!CitizenGpsMarkerLayer.validPosition(position)) {
        throw StateError('Invalid GPS coordinates');
      }
      setState(() {
        _initialGpsPosition = position;
        _currentLocation = LatLng(position.latitude, position.longitude);
        _locationState = _MapLocationState.ready;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _locationState = _MapLocationState.locationError;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingLocation = false;
        });
      }
    }

    // =========================
    // MOVE MAP TO USER LOCATION
    // =========================
  }

  Widget _buildLocationState() {
    final serviceDisabled = _locationState == _MapLocationState.serviceDisabled;
    final checking = _locationState == _MapLocationState.checking;
    final locationError = _locationState == _MapLocationState.locationError;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 48)
                  .clamp(0.0, double.infinity)
                  .toDouble(),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (checking)
                      const CircularProgressIndicator()
                    else
                      Icon(
                        serviceDisabled
                            ? Icons.location_off_outlined
                            : Icons.location_disabled_outlined,
                        size: 64,
                        color: Colors.green.shade700,
                      ),
                    const SizedBox(height: 20),
                    Text(
                      checking
                          ? "Checking location..."
                          : serviceDisabled
                          ? "Location is turned off"
                          : locationError
                          ? "Unable to access your location"
                          : "Location permission is required",
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!checking) ...[
                      const SizedBox(height: 10),
                      Text(
                        serviceDisabled
                            ? "Turn on your device location to use the map."
                            : locationError
                            ? "Please try again."
                            : "Allow Location permission so BARANGUARD can access your current location.",
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: _isCheckingLocation
                                ? null
                                : getCurrentLocation,
                            icon: const Icon(Icons.refresh),
                            label: const Text("Retry"),
                          ),
                          if (serviceDisabled)
                            OutlinedButton.icon(
                              onPressed: Geolocator.openLocationSettings,
                              icon: const Icon(Icons.settings_outlined),
                              label: const Text("Open Location Settings"),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================
  // INIT
  // =========================

  @override
  void initState() {
    super.initState();

    _lastNetworkStatus = _connectivityService.status;
    _connectivityService.addListener(_handleNetworkChange);

    if (widget.latitude != null && widget.longitude != null) {
      _currentLocation = LatLng(widget.latitude!, widget.longitude!);
    }
    getCurrentLocation();
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_handleNetworkChange);
    super.dispose();
  }

  // =========================
  // BUILD
  // =========================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // =========================
      // APP BAR
      // =========================
      appBar: widget.showAppBar
          ? AppBar(title: const Text("Report Map"))
          : null,

      // =========================
      // MAP
      // =========================
      body: _locationState != _MapLocationState.ready
          ? _buildLocationState()
          : FlutterMap(
              mapController: _mapController,

              options: MapOptions(
                initialCenter: _currentLocation,
                minZoom: 12.5,
                maxZoom: 20.0,
                initialZoom: widget.latitude != null && widget.longitude != null
                    ? 18
                    : 16,
              ),

              children: [
                // =========================
                // OPEN STREET MAP
                // =========================
                TileLayer(
                  urlTemplate: "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
                  userAgentPackageName: "com.example.baranguard",
                ),

                // =========================
                // REAL-TIME REPORT HEATMAP
                // =========================
                const ReportHeatmap(),
                const StoTomasBoundaryLayer(),

                // =========================
                // REPORT MARKERS
                // =========================
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  key: ValueKey(_markerStreamRevision),
                  stream: _reportService.watchReports(),

                  builder: (context, snapshot) {
                    // =========================
                    // ERROR
                    // =========================

                    if (snapshot.hasError) {
                      debugPrint(
                        "Citizen map report stream error: ${snapshot.error}",
                      );
                      _finishMarkerRetry();
                      return _mapStatusOverlay(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.cloud_off_outlined,
                                  color: Colors.red,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    "Unable to load report locations.\nCheck your internet connection.",
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _isRetryingMarkers
                                    ? null
                                    : _retryMarkers,
                                icon: _isRetryingMarkers
                                    ? const SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                        ),
                                      )
                                    : const Icon(Icons.refresh),
                                label: Text(
                                  _isRetryingMarkers ? "Retrying..." : "Retry",
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    // =========================
                    // NO DATA
                    // =========================

                    if (!snapshot.hasData) {
                      return _mapStatusOverlay(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.3,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _isRetryingMarkers
                                  ? "Retrying report locations..."
                                  : "Loading report locations...",
                            ),
                          ],
                        ),
                      );
                    }

                    _finishMarkerRetry();

                    final markers = <Marker>[];

                    // =========================
                    // LOOP THROUGH REPORTS
                    // =========================

                    for (final document in snapshot.data!.docs) {
                      final data = document.data();

                      if (!isOperationalReport(data)) continue;

                      // =========================
                      // LOCATION
                      // =========================

                      final latitude = (data["latitude"] as num?)?.toDouble();

                      final longitude = (data["longitude"] as num?)?.toDouble();

                      if (latitude == null || longitude == null) {
                        continue;
                      }

                      // =========================
                      // STATUS
                      // =========================

                      final status = data["status"]?.toString() ?? "Pending";
                      final markerColor = status == "In Progress"
                          ? AppColors.inProgress
                          : AppColors.pending;

                      // =========================
                      // STATUS TEXT COLOR
                      // =========================

                      Color statusTextColor;

                      if (status == "In Progress") {
                        statusTextColor = AppColors.inProgress;
                      } else {
                        statusTextColor = AppColors.pendingText;
                      }

                      // =========================
                      // MARKER
                      // =========================

                      markers.add(
                        Marker(
                          point: LatLng(latitude, longitude),

                          width: 48,
                          height: 48,

                          child: Semantics(
                            button: true,
                            label:
                                '${data["category"] ?? "Report"}, $status. Open report details',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              // =========================
                              // MARKER TAP
                              // =========================
                              onTap: () {
                                showDialog(
                                  context: context,

                                  builder: (context) {
                                    final screenSize = MediaQuery.sizeOf(
                                      context,
                                    );
                                    final dialogWidth = (screenSize.width - 80)
                                        .clamp(0.0, 480.0)
                                        .toDouble();

                                    return AlertDialog(
                                      // =========================
                                      // CATEGORY
                                      // =========================
                                      title: Text(
                                        data["category"]?.toString() ??
                                            "Report",
                                      ),

                                      // =========================
                                      // CONTENT
                                      // =========================
                                      content: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxHeight: screenSize.height * 0.72,
                                        ),

                                        child: SizedBox(
                                          width: dialogWidth,
                                          child: SingleChildScrollView(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,

                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,

                                              children: [
                                                // =========================
                                                // PHOTO
                                                // =========================
                                                if (data["imageUrl"] != null &&
                                                    data["imageUrl"]
                                                        .toString()
                                                        .isNotEmpty)
                                                  ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),

                                                    child: Semantics(
                                                      button: true,
                                                      label:
                                                          'Open incident photo full screen',
                                                      child: GestureDetector(
                                                        onTap: () =>
                                                            FullScreenReportImage.open(
                                                              context,
                                                              data["imageUrl"]
                                                                  .toString(),
                                                            ),
                                                        child: Image.network(
                                                          data["imageUrl"]
                                                              .toString(),

                                                          height: 180,
                                                          width:
                                                              double.infinity,

                                                          fit: BoxFit.cover,

                                                          // =========================
                                                          // PHOTO LOADING
                                                          // =========================
                                                          loadingBuilder:
                                                              (
                                                                context,
                                                                child,
                                                                loadingProgress,
                                                              ) {
                                                                if (loadingProgress ==
                                                                    null) {
                                                                  return child;
                                                                }

                                                                return Container(
                                                                  height: 180,
                                                                  width: double
                                                                      .infinity,

                                                                  alignment:
                                                                      Alignment
                                                                          .center,

                                                                  child:
                                                                      const CircularProgressIndicator(),
                                                                );
                                                              },

                                                          // =========================
                                                          // PHOTO ERROR
                                                          // =========================
                                                          errorBuilder:
                                                              (
                                                                context,
                                                                error,
                                                                stackTrace,
                                                              ) {
                                                                return Container(
                                                                  height: 180,
                                                                  width: double
                                                                      .infinity,

                                                                  alignment:
                                                                      Alignment
                                                                          .center,

                                                                  decoration: BoxDecoration(
                                                                    color: Colors
                                                                        .grey
                                                                        .shade200,

                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                          10,
                                                                        ),
                                                                  ),

                                                                  child: const Column(
                                                                    mainAxisAlignment:
                                                                        MainAxisAlignment
                                                                            .center,

                                                                    children: [
                                                                      Icon(
                                                                        Icons
                                                                            .broken_image,
                                                                        size:
                                                                            45,
                                                                        color: Colors
                                                                            .grey,
                                                                      ),

                                                                      SizedBox(
                                                                        height:
                                                                            8,
                                                                      ),

                                                                      Text(
                                                                        "Unable to load photo",
                                                                        style: TextStyle(
                                                                          color:
                                                                              Colors.grey,
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                );
                                                              },
                                                        ),
                                                      ),
                                                    ),
                                                  ),

                                                const SizedBox(height: 15),

                                                // =========================
                                                // STATUS
                                                // =========================
                                                const Text(
                                                  "Status",

                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),

                                                const SizedBox(height: 5),

                                                Text(
                                                  status,

                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: statusTextColor,
                                                  ),
                                                ),

                                                const SizedBox(height: 15),

                                                const Text(
                                                  "Purok / Subdivision",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),

                                                const SizedBox(height: 5),

                                                Text(
                                                  data["purokSubdivision"]
                                                          ?.toString() ??
                                                      "Not specified",
                                                ),

                                                const SizedBox(height: 15),

                                                const Text(
                                                  "Reported on",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),

                                                const SizedBox(height: 5),

                                                Text(
                                                  _formatMapReportDateTime(
                                                    data["createdAt"],
                                                  ),
                                                ),

                                                const SizedBox(height: 15),

                                                // =========================
                                                // DESCRIPTION
                                                // =========================
                                                const Text(
                                                  "Description",

                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),

                                                const SizedBox(height: 5),

                                                Text(
                                                  data["description"]
                                                          ?.toString() ??
                                                      "No description",
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),

                                      // =========================
                                      // CLOSE BUTTON
                                      // =========================
                                      actions: [
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(context);
                                          },

                                          child: const Text("Close"),
                                        ),
                                      ],
                                    );
                                  },
                                );
                              },

                              // Resolved reports are excluded by ReportService.
                              child: Center(
                                child: Container(
                                  width: 15,
                                  height: 15,

                                  decoration: BoxDecoration(
                                    color: markerColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }

                    // =========================
                    // MARKER LAYER
                    // =========================

                    return MarkerLayer(markers: markers);
                  },
                ),

                // =========================
                // LIVE DEVICE GPS (does not affect report markers or camera)
                // =========================
                CitizenGpsMarkerLayer(initialPosition: _initialGpsPosition),

                // =========================
                // HEATMAP LEGEND
                // =========================
                _mapLegend(),

                if (_connectivityService.status == NetworkStatus.checking)
                  _mapStatusOverlay(
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.3),
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text("Checking internet connection..."),
                        ),
                      ],
                    ),
                  )
                else if (_connectivityService.status == NetworkStatus.offline)
                  _offlineMapOverlay(),
              ],
            ),
    );
  }
}

String _formatMapReportDateTime(Object? value) {
  final date = value is Timestamp
      ? value.toDate().toLocal()
      : value is DateTime
      ? value.toLocal()
      : null;
  if (date == null) return "Not available";

  const months = <String>[
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  ];
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, "0");
  final period = date.hour < 12 ? "AM" : "PM";
  return "${months[date.month - 1]} ${date.day}, ${date.year} • "
      "$hour:$minute $period";
}
