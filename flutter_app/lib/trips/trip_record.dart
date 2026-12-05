import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../nav/route.dart';

class TripStats {
  const TripStats({
    required this.id,
    required this.completed,
    required this.distanceMeters,
    required this.elapsed,
    required this.moving,
    required this.unobserved,
    required this.maxSpeedKmh,
    required this.departures,
    required this.reroutes,
    required this.ascent,
    required this.descent,
    required this.sectors,
  });

  final int id;
  DateTime get started => DateTime.fromMicrosecondsSinceEpoch(id);
  final bool completed;
  final double distanceMeters;
  final Duration elapsed, moving, unobserved;
  Duration get stopped => elapsed - moving - unobserved;
  double? get averageKmh => moving.inMilliseconds == 0
      ? null
      : distanceMeters * 3600 / moving.inMilliseconds;
  final double maxSpeedKmh;
  final int departures, reroutes;
  final double? ascent, descent;
  final List<int> sectors;

  Map<String, Object?> toMap() => {
    'id': id, 'completed': completed, 'distance': distanceMeters,
    'elapsed': elapsed.inMilliseconds, 'moving': moving.inMilliseconds,
    'unobserved': unobserved.inMilliseconds, 'max': maxSpeedKmh,
    'departures': departures, 'reroutes': reroutes,
    'ascent': ascent, 'descent': descent, 'sectors': sectors,
  };

  factory TripStats.fromMap(Map<String, dynamic> map) => TripStats(
    id: map['id'] as int, completed: map['completed'] == true,
    distanceMeters: (map['distance'] as num).toDouble(),
    elapsed: Duration(milliseconds: map['elapsed'] as int),
    moving: Duration(milliseconds: map['moving'] as int),
    unobserved: Duration(milliseconds: map['unobserved'] as int),
    maxSpeedKmh: (map['max'] as num).toDouble(),
    departures: map['departures'] as int, reroutes: map['reroutes'] as int,
    ascent: (map['ascent'] as num?)?.toDouble(), descent: (map['descent'] as num?)?.toDouble(),
    sectors: (map['sectors'] as List).cast<int>(),
  );
}

class TripSample {
  const TripSample(this.position, this.elapsedMs, this.speedKmh, this.breakBefore);
  final LatLng position;
  final int elapsedMs;
  final double speedKmh;
  final bool breakBefore;

  List<Object> toList() => [
    position.latitude, position.longitude, elapsedMs, speedKmh, breakBefore,
  ];
  factory TripSample.fromList(List<dynamic> item) => TripSample(
    LatLng((item[0] as num).toDouble(), (item[1] as num).toDouble()),
    item[2] as int, (item[3] as num).toDouble(), item[4] == true,
  );
}

class TripRecord {
  const TripRecord(this.stats, this.samples);
  final TripStats stats;
  final List<TripSample> samples;
}

class TripTracker {
  TripTracker(this.started);
  final DateTime started;
  DateTime? _lastTimestamp;
  LatLng? _previous;
  double? _altitude;
  double _distance = 0, _maximum = 0, _ascent = 0, _descent = 0;
  bool _hasAltitude = false, _offRoute = false, _breakBefore = true;
  int _elapsed = 0, _moving = 0, _unobserved = 0, _reroutes = 0, _departures = 0;
  int _lastSectorEnd = 0, _sampleIntervalMs = 5000;
  final List<int> _sectors = [];
  List<TripSample> _samples = [];

  void rerouted() => _reroutes++;

  TripStats snapshot({bool completed = false}) => TripStats(
    id: started.microsecondsSinceEpoch, completed: completed,
    distanceMeters: _distance, elapsed: Duration(milliseconds: _elapsed),
    moving: Duration(milliseconds: _moving), unobserved: Duration(milliseconds: _unobserved),
    maxSpeedKmh: _maximum, departures: _departures, reroutes: _reroutes,
    ascent: _hasAltitude ? _ascent : null, descent: _hasAltitude ? _descent : null,
    sectors: List.unmodifiable(_sectors),
  );
  TripRecord record({bool completed = false}) => TripRecord(
    snapshot(completed: completed), List.unmodifiable(_samples),
  );

  void update(Position fix, {required bool offRoute}) {
    final timestamp = fix.timestamp;
    if (timestamp.isBefore(started) ||
        (_lastTimestamp != null && !timestamp.isAfter(_lastTimestamp!))) {
      return;
    }
    final dt = timestamp.difference(_lastTimestamp ?? started).inMilliseconds;
    _lastTimestamp = timestamp;
    _elapsed = timestamp.difference(started).inMilliseconds;
    if (offRoute && !_offRoute) _departures++;
    _offRoute = offRoute;
    final good = fix.accuracy.isFinite && fix.accuracy >= 0 && fix.accuracy <= 30;
    if (!good) {
      _previous = null;
      _altitude = null;
      _unobserved += dt;
      _breakBefore = true;
      return;
    }
    final point = LatLng(fix.latitude, fix.longitude);
    final last = _previous;
    _previous = point;
    final usable = last != null && dt > 0 && dt <= 10000;
    final rawSpeed = fix.speed;
    final speedValid = rawSpeed.isFinite && rawSpeed >= 0 && rawSpeed <= 90;
    var speed = speedValid ? rawSpeed : 0.0;
    if (!usable) {
      _unobserved += dt;
      _altitude = null;
      _breakBefore = true;
    } else {
      final delta = pointDistance(last, point);
      final inferred = delta * 1000 / dt;
      if (!speedValid && delta > math.max(5.0, fix.accuracy)) speed = inferred;
      final plausible = inferred <= 90 && delta <= math.max(15, speed * dt / 1000 * 2 + fix.accuracy);
      if (!plausible) {
        // A jump to another street must not become either mileage or stopped time.
        _unobserved += dt;
        _altitude = null;
        _breakBefore = true;
      } else if (speed >= 1.5) {
        final before = _distance;
        _distance += delta;
        _moving += dt;
        while ((_sectors.length + 1) * 1000 <= _distance && delta > 0) {
          final fraction = ((_sectors.length + 1) * 1000 - before) / delta;
          final crossing = _elapsed - dt + (fraction * dt).round();
          _sectors.add(crossing - _lastSectorEnd);
          _lastSectorEnd = crossing;
        }
      }
    }
    if (speedValid && fix.accuracy <= 20) _maximum = math.max(_maximum, speed * 3.6);
    // Android returns zero when there is no vertical accuracy estimate.
    if (fix.altitudeAccuracy > 0 && fix.altitudeAccuracy <= 10 && fix.altitude.isFinite) {
      _hasAltitude = true;
      final change = fix.altitude - (_altitude ?? fix.altitude);
      if (_altitude == null || change.abs() >= 3) {
        _altitude = fix.altitude;
        if (change.abs() <= 50) {
          _ascent += math.max(0, change);
          _descent += math.max(0, -change);
        }
      }
    } else {
      _altitude = null;
    }
    if (_samples.isEmpty || _breakBefore || _elapsed - _samples.last.elapsedMs >= _sampleIntervalMs) {
      if (_samples.length >= 2048) {
        final reduced = <TripSample>[_samples.first];
        for (var i = 2; i < _samples.length; i += 2) {
          final s = _samples[i];
          reduced.add(TripSample(s.position, s.elapsedMs, s.speedKmh, s.breakBefore || _samples[i - 1].breakBefore));
        }
        _breakBefore |= _samples.last.breakBefore;
        _samples = reduced;
        _sampleIntervalMs *= 2;
      }
      _samples.add(TripSample(point, _elapsed, speedValid ? speed * 3.6 : 0, _breakBefore));
      _breakBefore = false;
    }
  }
}

/// Two consecutive reliable fixes engage the chime. A five km/h release band
/// keeps it from flickering around the threshold; a lost fix must silence it.
class SpeedChimeGate {
  int _fast = 0;
  bool active = false;
  DateTime? _last;
  bool update(Position fix) {
    if (_last != null && !fix.timestamp.isAfter(_last!)) return active;
    if (_last != null && fix.timestamp.difference(_last!) > const Duration(seconds: 5)) reset();
    _last = fix.timestamp;
    final speed = fix.speed * 3.6;
    if (!speed.isFinite || speed < 0 || speed > 324 || !fix.accuracy.isFinite || fix.accuracy < 0 || fix.accuracy > 30 || speed <= 95) {
      reset();
    } else if (!active) {
      _fast = speed >= 100 ? _fast + 1 : 0;
      active = _fast >= 2;
    }
    return active;
  }
  void reset() {
    _fast = 0;
    active = false;
  }
}
