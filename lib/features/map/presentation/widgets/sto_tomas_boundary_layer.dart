import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Visual boundary only; does not participate in geofencing or map gestures.
class StoTomasBoundaryLayer extends StatelessWidget {
  const StoTomasBoundaryLayer({super.key});

  static const assetPath = 'assets/geo/sto_tomas_boundary.geojson';
  static final _loads = Expando<Future<List<Polygon>>>();

  static Future<List<Polygon>> _load(AssetBundle bundle) async =>
      parseGeoJson(await bundle.loadString(assetPath));

  @visibleForTesting
  static List<Polygon> parseGeoJson(String source) {
    final data = jsonDecode(source);
    if (data is! Map ||
        data['type'] != 'FeatureCollection' ||
        data['features'] is! List ||
        (data['features'] as List).isEmpty) {
      throw const FormatException('Invalid boundary collection');
    }

    List<LatLng> ring(dynamic value) {
      if (value is! List || value.length < 4) {
        throw const FormatException('Invalid boundary ring');
      }
      final points = value
          .map<LatLng>((position) {
            if (position is! List ||
                position.length < 2 ||
                position[0] is! num ||
                position[1] is! num) {
              throw const FormatException('Invalid boundary position');
            }
            final longitude = (position[0] as num).toDouble();
            final latitude = (position[1] as num).toDouble();
            if (!longitude.isFinite ||
                !latitude.isFinite ||
                longitude < -180 ||
                longitude > 180 ||
                latitude < -90 ||
                latitude > 90) {
              throw const FormatException('Invalid boundary coordinates');
            }
            return LatLng(latitude, longitude);
          })
          .toList(growable: false);
      if (points.first != points.last) {
        throw const FormatException('Unclosed boundary ring');
      }
      return points;
    }

    Polygon polygon(dynamic coordinates) {
      if (coordinates is! List || coordinates.isEmpty) {
        throw const FormatException('Invalid boundary polygon');
      }
      return Polygon(
        points: ring(coordinates.first),
        holePointsList: coordinates.skip(1).map(ring).toList(growable: false),
        borderColor: const Color(0xFFDC2626),
        borderStrokeWidth: 3,
        color: const Color(0xFFDC2626).withValues(alpha: 0),
      );
    }

    final polygons = <Polygon>[];
    for (final feature in data['features']) {
      if (feature is! Map ||
          feature['type'] != 'Feature' ||
          feature['geometry'] is! Map) {
        throw const FormatException('Invalid boundary feature');
      }
      final geometry = feature['geometry'];
      if (geometry['type'] == 'Polygon') {
        polygons.add(polygon(geometry['coordinates']));
      } else if (geometry['type'] == 'MultiPolygon' &&
          geometry['coordinates'] is List &&
          (geometry['coordinates'] as List).isNotEmpty) {
        polygons.addAll((geometry['coordinates'] as List).map(polygon));
      } else {
        throw const FormatException('Unsupported boundary geometry');
      }
    }
    return List.unmodifiable(polygons);
  }

  @override
  Widget build(BuildContext context) {
    final bundle = DefaultAssetBundle.of(context);
    return FutureBuilder<List<Polygon>>(
      future: _loads[bundle] ??= _load(bundle),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        return IgnorePointer(
          child: PolygonLayer(
            polygons: snapshot.data!,
            simplificationTolerance: 0,
          ),
        );
      },
    );
  }
}
