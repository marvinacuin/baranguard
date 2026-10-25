import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_heatmap_fix/flutter_map_heatmap_fix.dart';

/// Keeps the library's intensity reference independent of the display ceiling.
class ReportHeatmapTilesProvider extends HeatMapTilesProvider {
  ReportHeatmapTilesProvider({
    required super.dataSource,
    required super.heatMapOptions,
  });

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      super.getImage(
        coordinates,
        TileLayer(tileDimension: options.tileDimension, maxZoom: 18),
      );
}

class ReportHeatmapRenderingAdapter extends StatefulWidget {
  const ReportHeatmapRenderingAdapter({
    super.key,
    required this.heatMapOptions,
    required this.heatMapDataSource,
  });

  final HeatMapOptions heatMapOptions;
  final HeatMapDataSource heatMapDataSource;

  @override
  State<ReportHeatmapRenderingAdapter> createState() =>
      _ReportHeatmapRenderingAdapterState();
}

class _ReportHeatmapRenderingAdapterState
    extends State<ReportHeatmapRenderingAdapter> {
  late final String _pseudoUrl = DateTime.now().microsecondsSinceEpoch
      .toString();

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: widget.heatMapOptions.layerOpacity,
    child: TileLayer(
      tileDimension: 256,
      maxZoom: 20,
      urlTemplate: _pseudoUrl,
      tileDisplay: const TileDisplay.fadeIn(),
      tileProvider: ReportHeatmapTilesProvider(
        heatMapOptions: widget.heatMapOptions,
        dataSource: widget.heatMapDataSource,
      ),
    ),
  );
}
