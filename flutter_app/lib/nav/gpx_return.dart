import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart';

import 'route.dart';

enum GpxReturnKind { lastValid, start, forward }

typedef GpxReturnOptions = ({
  GpxReturnGuidance lastValid,
  GpxReturnGuidance? forward,
  GpxReturnGuidance? selected,
});

class GpxReturnGuidance {
  GpxReturnGuidance(GpxReturnTarget target, LatLng position)
    : kind = target.kind,
      point = target.point,
      distanceMeters = pointDistance(position, target.point),
      bearingDegrees = _bearing(position, target.point);

  final GpxReturnKind kind;
  final LatLng point;

  /// Straight-line distance, not distance along navigable roads.
  final double distanceMeters;

  /// Compass bearing clockwise from north.
  final double bearingDegrees;
}

class GpxReturnTarget {
  const GpxReturnTarget(this.kind, this.point, this.alongMeters);

  final GpxReturnKind kind;
  final LatLng point;
  final double alongMeters;
}

({GpxReturnTarget lastValid, GpxReturnTarget? forward}) gpxReturnTargets(
  RoadRoute route,
  LatLng position,
  double? lastValidMeters,
) {
  final offsets = route.offsets;
  final length = offsets.last;
  final metersPerOffset = route.distanceMeters / length;
  final lastOffset = lastValidMeters == null
      ? 0.0
      : (lastValidMeters / metersPerOffset).clamp(0.0, length).toDouble();
  final last = GpxReturnTarget(
    lastValidMeters == null ? GpxReturnKind.start : GpxReturnKind.lastValid,
    _pointAt(route, lastOffset),
    lastOffset * metersPerOffset,
  );
  if (lastOffset >= length) return (lastValid: last, forward: null);

  // Offer a distinct re-entry farther down the track, not simply the adjacent
  // GPS sample. Use the nearest point on that downstream portion of the GPX.
  final firstForward = math.min(length, lastOffset + 100 / metersPerOffset);
  final scaleX = math.cos(position.latitude * math.pi / 180);
  var bestDistance2 = double.infinity;
  var bestOffset = firstForward;
  for (var i = _segmentEnd(offsets, firstForward); i < offsets.length; i++) {
    final segmentLength = offsets[i] - offsets[i - 1];
    if (segmentLength == 0) continue;
    final a = route.points[i - 1];
    final b = route.points[i];
    final x = (a.longitude - position.longitude) * scaleX;
    final y = a.latitude - position.latitude;
    final dx = (b.longitude - a.longitude) * scaleX;
    final dy = b.latitude - a.latitude;
    final lowerBound = math.max(
      0.0,
      (firstForward - offsets[i - 1]) / segmentLength,
    );
    final fraction = (-(x * dx + y * dy) / (dx * dx + dy * dy)).clamp(
      lowerBound,
      1.0,
    );
    final nearestX = x + fraction * dx;
    final nearestY = y + fraction * dy;
    final distance2 = nearestX * nearestX + nearestY * nearestY;
    if (distance2 < bestDistance2) {
      bestDistance2 = distance2;
      bestOffset = offsets[i - 1] + fraction * segmentLength;
    }
  }
  return (
    lastValid: last,
    forward: GpxReturnTarget(
      GpxReturnKind.forward,
      _pointAt(route, bestOffset),
      bestOffset * metersPerOffset,
    ),
  );
}

int _segmentEnd(List<double> offsets, double distance) {
  var low = 1;
  var high = offsets.length - 1;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (offsets[mid] < distance) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low;
}

LatLng _pointAt(RoadRoute route, double offset) {
  if (offset <= 0) return route.points.first;
  if (offset >= route.offsets.last) return route.points.last;
  final i = _segmentEnd(route.offsets, offset);
  final start = route.points[i - 1];
  final end = route.points[i];
  final fraction =
      (offset - route.offsets[i - 1]) /
      (route.offsets[i] - route.offsets[i - 1]);
  return LatLng(
    start.latitude + (end.latitude - start.latitude) * fraction,
    start.longitude + (end.longitude - start.longitude) * fraction,
  );
}

double _bearing(LatLng from, LatLng to) {
  const radians = math.pi / 180;
  final start = from.latitude * radians;
  final end = to.latitude * radians;
  final longitude = (to.longitude - from.longitude) * radians;
  final y = math.sin(longitude) * math.cos(end);
  final x =
      math.cos(start) * math.sin(end) -
      math.sin(start) * math.cos(end) * math.cos(longitude);
  return (math.atan2(y, x) / radians + 360) % 360;
}
