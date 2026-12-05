import 'package:flutter/services.dart';

import 'route.dart';

const _channel = MethodChannel('rallynav/navigation');

Future<RoadRoute> addPaceNotes(RoadRoute route) async {
  try {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'paceNotes',
      [
        for (final point in route.points) [point.latitude, point.longitude],
      ],
    );
    if (result == null) return route;
    final length = (result['length'] as num).toDouble();
    if (length <= 0) return route;
    final notes = [
      for (final note in result['notes'] as List)
        RouteStep(
          (note['distance'] as num).toDouble() / length * route.distanceMeters,
          note['instruction'] as String,
          '',
          severity: note['severity'] as int?,
        ),
    ];
    final steps = [
      ...route.steps,
      ...notes.where(
        (note) => !route.steps.any(
          (step) => (step.atMeters - note.atMeters).abs() < 25,
        ),
      ),
    ]..sort((a, b) => a.atMeters.compareTo(b.atMeters));
    return RoadRoute(
      route.points,
      route.distanceMeters,
      route.durationSeconds,
      steps,
      elevationMeters: route.elevationMeters,
    );
  } on PlatformException {
    return route;
  } on MissingPluginException {
    return route;
  }
}

Future<bool> enableCopilotVoice() async =>
    await _channel.invokeMethod<bool>('enableVoice') ?? false;

Future<void> speakCopilot(String text) =>
    _channel.invokeMethod<void>('speak', text);

Future<void> stopCopilotVoice() => _channel.invokeMethod<void>('stopVoice');
