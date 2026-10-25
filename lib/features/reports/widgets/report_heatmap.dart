import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map_heatmap_fix/flutter_map_heatmap_fix.dart';
import 'report_heatmap_rendering_adapter.dart';

import 'package:baranguard/features/reports/services/report_service.dart';
import 'package:baranguard/features/reports/utils/report_visibility.dart';

class ReportHeatmap extends StatelessWidget {
  const ReportHeatmap({super.key});

  @override
  Widget build(BuildContext context) {
    final ReportService reportService = ReportService();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: reportService.watchReports(),

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const SizedBox.shrink();
        }

        if (!snapshot.hasData) {
          return const SizedBox.shrink();
        }

        final heatMapData = <WeightedLatLng>[];

        for (final document in snapshot.data!.docs) {
          final data = document.data();

          if (!isOperationalReport(data)) continue;

          final latitude = (data["latitude"] as num?)?.toDouble();

          final longitude = (data["longitude"] as num?)?.toDouble();

          if (latitude == null || longitude == null) {
            continue;
          }

          heatMapData.add(WeightedLatLng(LatLng(latitude, longitude), 1));
        }

        if (heatMapData.isEmpty) {
          return const SizedBox.shrink();
        }

        return ReportHeatmapRenderingAdapter(
          heatMapDataSource: InMemoryHeatMapDataSource(data: heatMapData),

          heatMapOptions: HeatMapOptions(
            minOpacity: 0.25,

            radius: 50,

            blurFactor: 0.8,

            gradient: {
              0.25: Colors.green,
              0.60: Colors.yellow,
              1.00: Colors.red,
            },
          ),
        );
      },
    );
  }
}
