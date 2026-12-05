import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'copilot.dart';
import 'route.dart';

const _channel = MethodChannel('rallynav/navigation');

Future<RoadRoute?> openGpx() async {
  final coordinates = await _channel.invokeListMethod<List<dynamic>>('openGpx');
  if (coordinates == null) return null;
  final points = [
    for (final p in coordinates)
      LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];
  var distance = 0.0;
  for (var i = 1; i < points.length; i++) {
    distance += pointDistance(points[i - 1], points[i]);
  }
  if (distance <= 0) {
    throw const FormatException('La trazada no tiene distancia.');
  }
  return addPaceNotes(
    RoadRoute(points, distance, 0, [
      RouteStep(distance, 'Llegar al destino', ''),
    ], elevationMeters: _readElevations(coordinates)),
  );
}

Future<void> saveRoute(RoadRoute route, {required bool fromGpx}) => _channel
    .invokeMethod<void>('saveRoute', encodeRoute(route, fromGpx: fromGpx));

String encodeRoute(RoadRoute route, {required bool fromGpx}) => jsonEncode({
  'fromGpx': fromGpx,
  'distance': route.distanceMeters,
  'duration': route.durationSeconds,
  'points': [
    for (var i = 0; i < route.points.length; i++)
      [
        route.points[i].latitude,
        route.points[i].longitude,
        ?route.elevationMeters?[i],
      ],
  ],
  'steps': [
    for (final s in route.steps)
      [
        s.atMeters,
        s.instruction,
        s.street,
        s.severity,
        ?s.leadMeters,
      ],
  ],
});

Future<({RoadRoute route, bool fromGpx})?> loadRoute() async {
  final text = await _channel.invokeMethod<String>('loadSavedRoute');
  return text == null ? null : decodeRoute(text);
}

({RoadRoute route, bool fromGpx})? decodeRoute(String text) {
  final map = jsonDecode(text) as Map<String, dynamic>;
  final coordinates = map['points'] as List;
  final points = [
    for (final p in coordinates)
      LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];
  final steps = [
    for (final s in map['steps'] as List)
      RouteStep(
        (s[0] as num).toDouble(),
        s[1] as String,
        s[2] as String,
        severity: s[3] as int?,
        leadMeters: s.length > 4 ? s[4] as int? : null,
      ),
  ];
  if (points.length < 2) return null;
  return (
    route: RoadRoute(
      points,
      (map['distance'] as num).toDouble(),
      (map['duration'] as num).toDouble(),
      steps,
      elevationMeters: _readElevations(coordinates),
    ),
    fromGpx: map['fromGpx'] == true,
  );
}

List<double?>? _readElevations(List<dynamic> coordinates) {
  List<double?>? elevations;
  for (var i = 0; i < coordinates.length; i++) {
    final point = coordinates[i] as List;
    if (point.length <= 2) continue;
    final altitude = point[2];
    if (altitude is num && altitude.isFinite) {
      (elevations ??= List<double?>.filled(coordinates.length, null))[i] =
          altitude.toDouble();
    }
  }
  return elevations;
}
