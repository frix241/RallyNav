import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:rallynav_flutter/nav/gpx_return.dart';
import 'package:rallynav_flutter/nav/route.dart';
import 'package:rallynav_flutter/nav/session.dart';
import 'package:rallynav_flutter/trips/trip_record.dart';
import 'package:rallynav_flutter/trips/trip_store.dart';

class _Location extends GeolocatorPlatform {
  final fixes = StreamController<Position>.broadcast();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
}

class _Trips extends TripStore {
  const _Trips();

  @override
  Future<bool> loadChime() async => false;

  @override
  Future<void> write(TripRecord record) async {}
}

Position _fix(
  DateTime timestamp, {
  double latitude = 0,
  double longitude = 0,
  double accuracy = 5,
}) => Position(
  timestamp: timestamp,
  latitude: latitude,
  longitude: longitude,
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 10,
  speedAccuracy: 0,
);

RoadRoute _route() => RoadRoute(
  const [LatLng(0, 0), LatLng(.01, 0)],
  1112,
  120,
  const [RouteStep(25, 'Girar a la izquierda', '')],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const navigation = MethodChannel('rallynav/navigation');
  late _Location location;
  late List<MethodCall> voice;

  setUp(() {
    final previous = GeolocatorPlatform.instance;
    location = _Location();
    GeolocatorPlatform.instance = location;
    voice = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(navigation, (call) async {
      switch (call.method) {
        case 'enableVoice':
          return true;
        case 'speak':
        case 'stopVoice':
          voice.add(call);
      }
      return null;
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(navigation, null);
      GeolocatorPlatform.instance = previous;
      await location.fixes.close();
    });
  });

  testWidgets('stale, inaccurate and disconnected fixes suspend navigation', (
    tester,
  ) async {
    final session = NavigationSession(tripStore: const _Trips());
    try {
      await session.openSaved(_route(), fromGpx: true);
      await session.toggleVoice();
      session.startGuidance();
      await tester.pump();
      final now = DateTime.now();
      location.fixes.add(_fix(now.subtract(const Duration(seconds: 11))));
      await tester.pump();
      expect(session.gpsStatus, GpsStatus.lost);
      expect(session.position, isNull);
      expect(voice, isEmpty);

      final nearlyExpired = now.subtract(const Duration(seconds: 9));
      location.fixes.add(_fix(nearlyExpired));
      await tester.pump();
      expect(session.maneuver?.instruction, 'Girar a la izquierda');
      expect(voice.map((call) => call.method), ['speak']);
      await tester.pump(const Duration(seconds: 2));
      expect(session.gpsStatus, GpsStatus.lost);
      expect(session.position, isNull);
      expect(session.remaining, isNull);
      expect(voice.last.method, 'stopVoice');
      await session.repeatGuidance();
      expect(voice.map((call) => call.method), ['speak', 'stopVoice']);

      location.fixes.add(_fix(now));
      await tester.pump();
      expect(session.gpsStatus, GpsStatus.ready);
      expect(voice.last.method, 'speak');
      final inaccurate = now.add(const Duration(milliseconds: 1));
      location.fixes.add(_fix(inaccurate, accuracy: 80));
      await tester.pump();
      expect(session.gpsStatus, GpsStatus.inaccurate);
      expect(session.position, isNull);
      expect(session.maneuver, isNull);
      expect(voice.last.method, 'stopVoice');
      location.fixes.add(_fix(now));
      await tester.pump();
      expect(session.gpsStatus, GpsStatus.inaccurate);

      final fresh = now.add(const Duration(milliseconds: 2));
      location.fixes.add(_fix(fresh));
      await tester.pump();
      expect(voice.last.method, 'speak');
      location.fixes.addError(StateError('provider disconnected'));
      await tester.pump();
      expect(session.gpsStatus, GpsStatus.disconnected);
      expect(session.position, isNull);
      expect(session.maneuver, isNull);
      expect(voice.last.method, 'stopVoice');

      await session.locate();
      location.fixes.add(_fix(now.add(const Duration(milliseconds: 3))));
      await tester.pump();
      expect(session.gpsStatus, GpsStatus.ready);
      expect(session.maneuver?.instruction, 'Girar a la izquierda');
      expect(voice.last.method, 'speak');
    } finally {
      session.dispose();
    }
  });

  testWidgets(
    'lateral deviation pauses speech and failed online reroute keeps the route',
    (tester) async {
      final original = _route();
      final requests = <Completer<RoadRoute>>[];
      final session = NavigationSession(
        tripStore: const _Trips(),
        routeRequester: (_, _) {
          final response = Completer<RoadRoute>();
          requests.add(response);
          return response.future;
        },
      );
      try {
        await session.openSaved(original, fromGpx: false);
        await session.toggleVoice();
        session.startGuidance();
        await tester.pump();
        final now = DateTime.now();
        var fixIndex = 0;
        Future<void> update(double longitude) async {
          location.fixes.add(
            _fix(
              now.add(Duration(milliseconds: fixIndex++)),
              longitude: longitude,
            ),
          );
          await tester.pump();
        }

        await update(0);
        expect(voice.last.method, 'speak');
        await update(.001);
        expect(session.suspectedOffRoute, isTrue);
        expect(session.offRoute, isFalse);
        expect(session.maneuver, isNull);
        expect(voice.last.method, 'stopVoice');
        await session.repeatGuidance();
        expect(voice.map((call) => call.method), ['speak', 'stopVoice']);
        await update(.001);
        expect(requests, isEmpty);
        await update(.001);
        expect(session.offRoute, isTrue);
        expect(session.gpxReturn, isNull);
        expect(session.calculating, isTrue);
        expect(requests, hasLength(1));
        requests.single.completeError(StateError('offline'));
        await tester.pump();
        expect(session.calculating, isFalse);
        expect(session.notice, isNotNull);
        expect(session.route, same(original));
        expect(session.maneuver, isNull);
        await update(.001);
        expect(requests, hasLength(1));

        final retry = session.calculate();
        expect(requests, hasLength(2));
        await update(0);
        expect(session.offRoute, isFalse);
        expect(session.suspectedOffRoute, isFalse);
        expect(session.notice, isNull);
        expect(session.calculating, isFalse);
        requests.last.complete(_route());
        await retry;
        expect(session.route, same(original));
        expect(session.maneuver?.instruction, 'Girar a la izquierda');
        expect(voice.last.method, 'speak');
      } finally {
        session.dispose();
      }
    },
  );

  testWidgets(
    'GPX return points stay on the original track and resume guidance on re-entry',
    (tester) async {
      final route = RoadRoute(
        const [LatLng(0, 0), LatLng(.01, 0)],
        1112,
        120,
        const [
          RouteStep(250, 'Girar a la izquierda', ''),
          RouteStep(690, 'Girar a la derecha', ''),
        ],
      );
      var requests = 0;
      final session = NavigationSession(
        tripStore: const _Trips(),
        routeRequester: (_, _) async {
          requests++;
          throw StateError('offline');
        },
      );
      try {
        await session.openSaved(route, fromGpx: true);
        await session.toggleVoice();
        session.startGuidance();
        await tester.pump();
        final now = DateTime.now();
        var fixIndex = 0;
        Future<void> update(
          double latitude,
          double longitude, {
          double accuracy = 5,
        }) async {
          location.fixes.add(
            _fix(
              now.add(Duration(milliseconds: fixIndex++)),
              latitude: latitude,
              longitude: longitude,
              accuracy: accuracy,
            ),
          );
          await tester.pump();
        }

        await update(.002, 0);
        expect(voice.last.method, 'speak');
        await update(.006, .001);
        expect(session.suspectedOffRoute, isTrue);
        expect(session.gpxReturn, isNull);
        expect(session.maneuver, isNull);
        expect(voice.last.method, 'stopVoice');
        await update(.006, .001);
        await update(.006, .001);

        final options = session.gpxReturn!;
        final forward = options.forward!;
        expect(options.lastValid.kind, GpxReturnKind.lastValid);
        expect(options.lastValid.point.latitude, closeTo(.002, 1e-8));
        expect(options.lastValid.point.longitude, 0);
        expect(options.lastValid.distanceMeters, closeTo(458, 2));
        expect(forward.point.latitude, closeTo(.006, 1e-8));
        expect(forward.point.longitude, 0);
        expect(forward.distanceMeters, closeTo(111, 1));
        expect(forward.bearingDegrees, closeTo(270, 1));
        expect(session.remaining, isNull);
        expect(session.route, same(route));

        session.selectGpxReturn(GpxReturnKind.lastValid);
        await update(.006, 0);
        expect(session.offRoute, isTrue);
        expect(session.maneuver, isNull);
        session.selectGpxReturn(GpxReturnKind.forward);
        await update(.007, .001);
        expect(session.gpxReturn!.selected!.point, forward.point);
        expect(session.gpxReturn!.selected!.distanceMeters, closeTo(157, 1));
        await update(.006, 0, accuracy: 80);
        expect(session.gpxReturn, isNull);
        expect(session.maneuver, isNull);
        await update(.002, 0);
        expect(session.gpxReturn!.selected!.kind, GpxReturnKind.forward);
        expect(session.maneuver, isNull);
        await update(.006, 0);
        expect(session.offRoute, isFalse);
        expect(session.gpxReturn, isNull);
        expect(session.maneuver, same(route.steps.last));
        expect(voice.map((call) => call.method), [
          'speak',
          'stopVoice',
          'speak',
        ]);
        expect(session.route, same(route));
        expect(session.calculating, isFalse);
        expect(requests, 0);
      } finally {
        session.dispose();
      }
    },
  );

  testWidgets('GPX started off track can rejoin a farther parallel section', (
    tester,
  ) async {
    final route = RoadRoute(
      const [
        LatLng(0, 0),
        LatLng(.01, 0),
        LatLng(.01, .0005),
        LatLng(0, .0005),
      ],
      2280,
      0,
      const [],
    );
    final session = NavigationSession(tripStore: const _Trips());
    try {
      await session.openSaved(route, fromGpx: true);
      session.startGuidance();
      await tester.pump();
      final now = DateTime.now();
      for (var i = 0; i < 3; i++) {
        location.fixes.add(
          _fix(
            now.add(Duration(milliseconds: i)),
            latitude: -.002,
            longitude: .001,
          ),
        );
        await tester.pump();
      }
      expect(session.gpxReturn!.lastValid.kind, GpxReturnKind.start);
      expect(session.gpxReturn!.lastValid.point, route.points.first);
      expect(session.gpxReturn!.selected, isNull);

      location.fixes.add(
        _fix(
          now.add(const Duration(milliseconds: 3)),
          latitude: .002,
          longitude: .0005,
        ),
      );
      await tester.pump();
      expect(session.offRoute, isFalse);
      expect(session.gpxReturn, isNull);
      expect(session.remaining, closeTo(222, 1));
      expect(session.route, same(route));
    } finally {
      session.dispose();
    }
  });
}
