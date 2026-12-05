import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart';

const _metersPerDegree = 111195.0;

class RoadRoute {
  RoadRoute(
    this.points,
    this.distanceMeters,
    this.durationSeconds,
    this.steps, {
    this.elevationMeters,
  }) : assert(
         elevationMeters == null || elevationMeters.length == points.length,
       ),
       offsets = _offsets(points);

  RoadRoute._withSteps(RoadRoute route, this.steps)
    : points = route.points,
      distanceMeters = route.distanceMeters,
      durationSeconds = route.durationSeconds,
      offsets = route.offsets,
      elevationMeters = route.elevationMeters;

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<RouteStep> steps;
  final List<double> offsets;

  /// Altitudes in meters, indexed like [points]. Null entries denote gaps.
  final List<double?>? elevationMeters;

  /// Replaces the instructions without recomputing the route geometry.
  RoadRoute withSteps(List<RouteStep> steps) =>
      RoadRoute._withSteps(this, steps);

  static RoadRoute fromOsrm(Map<String, dynamic> response) {
    final routes = response['routes'] as List?;
    if (response['code'] != 'Ok' || routes == null || routes.isEmpty) {
      throw const FormatException('No se encontró una ruta por carretera.');
    }
    final route = routes.first as Map;
    final points = (route['geometry']['coordinates'] as List)
        .map(
          (point) => LatLng(
            (point[1] as num).toDouble(),
            (point[0] as num).toDouble(),
          ),
        )
        .toList(growable: false);
    if (points.length < 2) {
      throw const FormatException('La ruta no contiene un trazado válido.');
    }

    final steps = <RouteStep>[];
    var distance = 0.0;
    for (final leg in route['legs'] as List) {
      for (final step in leg['steps'] as List) {
        final maneuver = step['maneuver'] as Map;
        final instruction = _instruction(
          maneuver['type'] as String,
          maneuver['modifier'] as String?,
        );
        if (instruction != null) {
          steps.add(
            RouteStep(
              distance,
              instruction,
              (step['name'] as String?)?.trim() ?? '',
            ),
          );
        }
        distance += (step['distance'] as num).toDouble();
      }
    }
    return RoadRoute(
      points,
      (route['distance'] as num).toDouble(),
      (route['duration'] as num).toDouble(),
      List.unmodifiable(steps),
    );
  }

  static List<double> _offsets(List<LatLng> points) {
    final offsets = <double>[0];
    for (var i = 1; i < points.length; i++) {
      offsets.add(offsets.last + pointDistance(points[i - 1], points[i]));
    }
    return offsets;
  }

  RoutePosition match(LatLng position, {double? lastDistance}) {
    final scaleX =
        _metersPerDegree * math.cos(position.latitude * math.pi / 180);
    var result = const RoutePosition(0, double.infinity);
    var bestScore = double.infinity;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final ax = (a.longitude - position.longitude) * scaleX;
      final ay = (a.latitude - position.latitude) * _metersPerDegree;
      final dx = (b.longitude - a.longitude) * scaleX;
      final dy = (b.latitude - a.latitude) * _metersPerDegree;
      final length2 = dx * dx + dy * dy;
      if (length2 == 0) continue;
      final fraction = (-(ax * dx + ay * dy) / length2).clamp(0.0, 1.0);
      final x = ax + fraction * dx;
      final y = ay + fraction * dy;
      final lateral = math.sqrt(x * x + y * y);
      final along =
          (offsets[i - 1] + (offsets[i] - offsets[i - 1]) * fraction) /
          offsets.last *
          distanceMeters;
      final score =
          lateral +
          (lastDistance == null
              ? 0
              : math.min(100.0, (along - lastDistance).abs() * 0.08));
      if (score < bestScore) {
        bestScore = score;
        result = RoutePosition(along, lateral);
      }
    }
    return result;
  }
}

class RoutePosition {
  const RoutePosition(this.alongMeters, this.lateralMeters);
  final double alongMeters;
  final double lateralMeters;
}

class RouteStep {
  const RouteStep(
    this.atMeters,
    this.instruction,
    this.street, {
    this.severity,
    this.leadMeters,
  });
  final int? severity;
  final double atMeters;
  final String instruction;
  final String street;
  final int? leadMeters;
  bool get isUserNote => leadMeters != null;
}

double pointDistance(LatLng a, LatLng b) {
  final x =
      (b.longitude - a.longitude) *
      math.cos((a.latitude + b.latitude) * math.pi / 360);
  final y = b.latitude - a.latitude;
  return _metersPerDegree * math.sqrt(x * x + y * y);
}

String? _instruction(String type, String? modifier) {
  if (type == 'depart') return null;
  if (type == 'arrive') return 'Llegar al destino';
  if (type.contains('roundabout') || type.contains('rotary')) {
    return 'Tomar la rotonda';
  }
  if (modifier == 'uturn') return 'Dar la vuelta';
  if (modifier?.contains('left') ?? false) {
    return switch (modifier) {
      'slight left' => 'Mantente a la izquierda',
      'sharp left' => 'Giro cerrado a la izquierda',
      _ => 'Gira a la izquierda',
    };
  }
  if (modifier?.contains('right') ?? false) {
    return switch (modifier) {
      'slight right' => 'Mantente a la derecha',
      'sharp right' => 'Giro cerrado a la derecha',
      _ => 'Gira a la derecha',
    };
  }
  return 'Sigue recto';
}

Future<RoadRoute> requestRoute(LatLng origin, LatLng destination) async {
  String coord(LatLng point) =>
      '${point.longitude.toStringAsFixed(6)},${point.latitude.toStringAsFixed(6)}';
  final uri = Uri.https(
    'router.project-osrm.org',
    '/route/v1/driving/${coord(origin)};${coord(destination)}',
    {'steps': 'true', 'geometries': 'geojson', 'overview': 'full'},
  );
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.userAgentHeader, 'RallyNav Flutter/1.0');
    final response = await request.close().timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw const FormatException('El servidor no pudo calcular la ruta.');
    }
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 12));
    return RoadRoute.fromOsrm(jsonDecode(body) as Map<String, dynamic>);
  } finally {
    client.close(force: true);
  }
}
