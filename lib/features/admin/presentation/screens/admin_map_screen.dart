import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:baranguard/features/reports/services/report_service.dart';
import 'package:baranguard/features/reports/widgets/report_heatmap.dart';
import 'package:baranguard/features/reports/widgets/full_screen_report_image.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../map/presentation/widgets/sto_tomas_boundary_layer.dart';

class AdminMapScreen extends StatefulWidget {
  final double? latitude;
  final double? longitude;

  const AdminMapScreen({super.key, this.latitude, this.longitude});

  // Geographic extent verified from assets/geo/sto_tomas_boundary.geojson.
  static final _boundaryBounds = LatLngBounds(
    const LatLng(14.298873188000073, 121.06178177000004),
    const LatLng(14.32991099700007, 121.0824607620001),
  );

  @visibleForTesting
  static MapOptions initialCameraOptions({
    double? latitude,
    double? longitude,
  }) {
    final reportFocused = latitude != null && longitude != null;
    return MapOptions(
      initialCenter: reportFocused
          ? LatLng(latitude, longitude)
          : _boundaryBounds.center,
      initialCameraFit: reportFocused
          ? null
          : CameraFit.bounds(
              bounds: _boundaryBounds,
              padding: const EdgeInsets.all(24),
              maxZoom: 15,
            ),
      minZoom: 12.5,
      maxZoom: 20.0,
      initialZoom: reportFocused ? 18 : 15,
    );
  }

  @override
  State<AdminMapScreen> createState() => _AdminMapScreenState();
}

class _AdminMapScreenState extends State<AdminMapScreen> {
  final MapController _mapController = MapController();
  final ReportService _reportService = ReportService();
  final ConnectivityService _connectivityService = ConnectivityService.instance;
  NetworkStatus _networkStatus = NetworkStatus.checking;
  bool _isRetrying = false;
  int _streamRevision = 0;
  bool _isMapLegendExpanded = true;

  @override
  void initState() {
    super.initState();
    _networkStatus = _connectivityService.status;
    _connectivityService.addListener(_onNetworkChanged);
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_onNetworkChanged);
    super.dispose();
  }

  void _onNetworkChanged() {
    if (!mounted) return;
    final status = _connectivityService.status;
    if (_networkStatus == NetworkStatus.offline &&
        !_isRetrying &&
        status != NetworkStatus.offline) {
      return;
    }
    setState(() => _networkStatus = status);
  }

  Future<void> _retry() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _networkStatus = NetworkStatus.checking;
    });
    final status = await _connectivityService.refresh();
    if (!mounted) return;
    setState(() {
      _networkStatus = status;
      _isRetrying = false;
      if (status == NetworkStatus.online) _streamRevision++;
    });
  }

  Widget _overlay(Widget child) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            elevation: 4,
            child: Padding(padding: const EdgeInsets.all(14), child: child),
          ),
        ),
      ),
    ),
  );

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Report Map")),

      body: FlutterMap(
        mapController: _mapController,

        options: AdminMapScreen.initialCameraOptions(
          latitude: widget.latitude,
          longitude: widget.longitude,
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
            key: ValueKey(_streamRevision),
            stream: _reportService.watchReports(),

            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return SafeArea(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Unable to load report locations.',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: _isRetrying ? null : _retry,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              if (!snapshot.hasData) {
                return const SizedBox.shrink();
              }

              final markers = <Marker>[];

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
                        onTap: () {
                          showDialog(
                            context: context,

                            builder: (context) {
                              final screenSize = MediaQuery.sizeOf(context);
                              final dialogWidth = (screenSize.width - 80)
                                  .clamp(0.0, 480.0)
                                  .toDouble();

                              return AlertDialog(
                                // =========================
                                // CATEGORY
                                // =========================
                                title: Text(
                                  data["category"]?.toString() ?? "Report",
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
                                                  BorderRadius.circular(10),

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
                                                    data["imageUrl"].toString(),

                                                    height: 180,
                                                    width: double.infinity,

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
                                                            width:
                                                                double.infinity,

                                                            alignment: Alignment
                                                                .center,

                                                            child:
                                                                const CircularProgressIndicator(),
                                                          );
                                                        },

                                                    // =========================
                                                    // PHOTO ERROR
                                                    // =========================
                                                    errorBuilder: (context, error, stackTrace) {
                                                      return Container(
                                                        height: 180,
                                                        width: double.infinity,

                                                        alignment:
                                                            Alignment.center,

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
                                                              size: 45,
                                                              color:
                                                                  Colors.grey,
                                                            ),

                                                            SizedBox(height: 8),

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

                                              // ONLY THE STATUS
                                              // TEXT COLOR CHANGES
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
                                            data["description"]?.toString() ??
                                                "No description",
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),

                                // =========================
                                // CLOSE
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

                        // Resolved reports are excluded by watchReports().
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

              return MarkerLayer(markers: markers);
            },
          ),
          _mapLegend(),
          if (_networkStatus == NetworkStatus.checking)
            _overlay(
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  SizedBox(width: 10),
                  Text("Checking internet connection..."),
                ],
              ),
            )
          else if (_networkStatus == NetworkStatus.offline)
            _overlay(
              Column(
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
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _isRetrying ? null : _retry,
                      icon: _isRetrying
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                              ),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(_isRetrying ? "Retrying..." : "Retry"),
                    ),
                  ),
                ],
              ),
            ),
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
