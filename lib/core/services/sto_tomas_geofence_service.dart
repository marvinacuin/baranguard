import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

class StoTomasGeofenceException implements Exception {
  const StoTomasGeofenceException(this.message);

  final String message;
}

class StoTomasGeofenceService {
  // ==========================================================
  // BARANGUARD GEOFENCE CONFIGURATION
  // true  = Enforce Barangay Sto. Tomas geographic restriction.
  // false = Development/school testing outside Sto. Tomas.
  // IMPORTANT: Set this to true before final deployment.
  // ==========================================================
  static const bool enableStoTomasGeofence = true;

  static const _validationUnavailable =
      'Location validation is temporarily unavailable. Please try again.';
  static List<List<List<_BoundaryPoint>>>? _cachedPolygons;

  static Future<void> validateRegistration() async {
    if (!enableStoTomasGeofence) return;

    late final Position position;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const StoTomasGeofenceException(
          'Turn on your device location and try again.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const StoTomasGeofenceException(
          'Enable location permission in your device settings and try again.',
        );
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw const StoTomasGeofenceException(
          'Allow location access and try again.',
        );
      }
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      ).timeout(const Duration(seconds: 20));
    } on StoTomasGeofenceException {
      rethrow;
    } catch (_) {
      throw const StoTomasGeofenceException(
        'Unable to get your current location. Please try again.',
      );
    }
    await validateCoordinates(
      latitude: position.latitude,
      longitude: position.longitude,
      outsideMessage:
          'Account registration is only available within Barangay Sto. Tomas.',
    );
  }

  static Future<void> validateCoordinates({
    required double latitude,
    required double longitude,
    required String outsideMessage,
  }) async {
    if (!enableStoTomasGeofence) return;
    if (!_validCoordinates(longitude, latitude)) {
      throw const StoTomasGeofenceException(
        'Unable to validate this location. Please try again.',
      );
    }
    late final List<List<List<_BoundaryPoint>>> polygons;
    try {
      polygons = _cachedPolygons ??= _parseBoundary(
        jsonDecode(
          await rootBundle.loadString('assets/geo/sto_tomas_boundary.geojson'),
        ),
      );
    } catch (_) {
      throw const StoTomasGeofenceException(_validationUnavailable);
    }
    final point = _BoundaryPoint(longitude, latitude);
    for (final polygon in polygons) {
      // Fail closed on outer and hole edges; no geographic buffer is added.
      if (_ringRelation(point, polygon.first) != 1) continue;
      if (polygon.skip(1).every((ring) => _ringRelation(point, ring) == -1)) {
        return;
      }
    }
    throw StoTomasGeofenceException(outsideMessage);
  }

  static List<List<List<_BoundaryPoint>>> _parseBoundary(dynamic data) {
    if (data is! Map ||
        data['type'] != 'FeatureCollection' ||
        data['features'] is! List ||
        (data['features'] as List).isEmpty) {
      throw const FormatException('Invalid boundary collection');
    }
    final polygons = <List<List<_BoundaryPoint>>>[];
    for (final feature in data['features']) {
      if (feature is! Map || feature['type'] != 'Feature') {
        throw const FormatException('Invalid feature');
      }
      final geometry = feature['geometry'];
      if (geometry is! Map) throw const FormatException('Missing geometry');
      final coordinates = geometry['coordinates'];
      if (geometry['type'] == 'Polygon') {
        polygons.add(_parsePolygon(coordinates));
      } else if (geometry['type'] == 'MultiPolygon' &&
          coordinates is List &&
          coordinates.isNotEmpty) {
        for (final polygon in coordinates) {
          polygons.add(_parsePolygon(polygon));
        }
      } else {
        throw const FormatException('Unsupported geometry');
      }
    }
    return polygons;
  }

  static List<List<_BoundaryPoint>> _parsePolygon(dynamic coordinates) {
    if (coordinates is! List || coordinates.isEmpty) {
      throw const FormatException('Invalid polygon');
    }
    return coordinates.map<List<_BoundaryPoint>>((ring) {
      if (ring is! List || ring.length < 4) {
        throw const FormatException('Invalid ring');
      }
      final points = ring.map<_BoundaryPoint>((coordinate) {
        if (coordinate is! List ||
            coordinate.length < 2 ||
            coordinate.any((value) => value is! num || !value.isFinite)) {
          throw const FormatException('Invalid coordinate');
        }
        final x = (coordinate[0] as num).toDouble();
        final y = (coordinate[1] as num).toDouble();
        if (!_validCoordinates(x, y)) {
          throw const FormatException('Coordinate out of range');
        }
        return _BoundaryPoint(x, y);
      }).toList();
      if (points.first.x != points.last.x || points.first.y != points.last.y) {
        throw const FormatException('Unclosed ring');
      }
      var area = 0.0;
      for (var i = 0; i < points.length - 1; i++) {
        final a = points[i];
        final b = points[i + 1];
        area +=
            (a.x - points.first.x) * (b.y - points.first.y) -
            (b.x - points.first.x) * (a.y - points.first.y);
      }
      if (!area.isFinite || area == 0) {
        throw const FormatException('Degenerate ring');
      }
      return points;
    }).toList();
  }

  static bool _validCoordinates(double x, double y) =>
      x.isFinite && y.isFinite && x >= -180 && x <= 180 && y >= -90 && y <= 90;

  // -1 outside, 0 on edge, 1 inside (independent of ring winding).
  static int _ringRelation(_BoundaryPoint point, List<_BoundaryPoint> ring) {
    var inside = false;
    for (var i = 0; i < ring.length - 1; i++) {
      final a = ring[i];
      final b = ring[i + 1];
      final cross =
          (point.x - a.x) * (b.y - a.y) - (point.y - a.y) * (b.x - a.x);
      if (cross == 0 &&
          point.x >= (a.x < b.x ? a.x : b.x) &&
          point.x <= (a.x > b.x ? a.x : b.x) &&
          point.y >= (a.y < b.y ? a.y : b.y) &&
          point.y <= (a.y > b.y ? a.y : b.y)) {
        return 0;
      }
      if ((a.y > point.y) != (b.y > point.y) &&
          point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x) {
        inside = !inside;
      }
    }
    return inside ? 1 : -1;
  }
}

class _BoundaryPoint {
  const _BoundaryPoint(this.x, this.y);

  final double x;
  final double y;
}
