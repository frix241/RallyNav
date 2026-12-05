import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:rallynav_flutter/nav/route.dart';

void main() {
  test('parses OSRM coordinates and cumulative maneuver distances', () {
    final route = RoadRoute.fromOsrm({
      'code': 'Ok',
      'routes': [
        {
          'distance': 1000,
          'duration': 120,
          'geometry': {
            'coordinates': [
              [-71.53, -16.4],
              [-71.53, -16.39],
            ],
          },
          'legs': [
            {
              'steps': [
                {
                  'distance': 350,
                  'maneuver': {'type': 'depart'},
                },
                {
                  'distance': 650,
                  'name': 'Avenida Lima',
                  'maneuver': {'type': 'turn', 'modifier': 'right'},
                },
                {
                  'distance': 0,
                  'maneuver': {'type': 'arrive'},
                },
              ],
            },
          ],
        },
      ],
    });
    expect(route.points.first, const LatLng(-16.4, -71.53));
    expect(route.steps.first.atMeters, 350);
    expect(route.steps.first.instruction, 'Gira a la derecha');
    expect(route.steps.last.atMeters, 1000);
    final match = route.match(const LatLng(-16.395, -71.53));
    expect(match.alongMeters, closeTo(500, 1));
    expect(match.lateralMeters, closeTo(0, 1));
  });

  test('reports lateral distance for a fix off the route', () {
    final route = RoadRoute(
      [const LatLng(-16.40, -71.53), const LatLng(-16.39, -71.53)],
      1000,
      120,
      [],
    );
    expect(
      route.match(const LatLng(-16.395, -71.531)).lateralMeters,
      greaterThan(95),
    );
  });
}
