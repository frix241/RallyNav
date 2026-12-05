import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show basicLocaleListResolution;
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../l10n/app_localizations.dart';
import '../trips/trip_record.dart';
import '../settings/preferences.dart';
import '../ui/format.dart';
import '../trips/trip_store.dart';
import 'copilot.dart';
import 'gpx_return.dart';
import 'local_routes.dart';
import 'route.dart';

enum GpsStatus { searching, ready, inaccurate, lost, disconnected }

class NavigationSession extends ChangeNotifier {
  NavigationSession({
    this.tripStore = const TripStore(),
    Future<RoadRoute> Function(LatLng, LatLng) routeRequester = requestRoute,
  }) : _requestRoute = routeRequester {
    unawaited(_restoreChime());
  }

  final TripStore tripStore;
  final Future<RoadRoute> Function(LatLng, LatLng) _requestRoute;

  AppLocalizations get _strings => lookupAppLocalizations(
    basicLocaleListResolution(
      PlatformDispatcher.instance.locales,
      AppLocalizations.supportedLocales,
    ),
  );
  TripTracker? _tracker;
  TripRecord? _justFinished;
  TripStats? get lastFinishedTrip => _justFinished?.stats;
  TripRecord? cachedTrip(int id) =>
      _justFinished?.stats.id == id ? _justFinished : null;
  TripStats? get liveTrip => _tracker?.snapshot();
  TripRecord? get liveRecord => _tracker?.record();
  bool get navigating => _tracker != null;
  bool chimeEnabled = false;
  bool _chimeChanged = false;
  final _chimeGate = SpeedChimeGate();
  int _lastCheckpoint = 0;
  bool _arrived = false;
  LatLng? plannedOrigin;
  bool pickingOrigin = false;
  void pickOriginOnMap(bool origin) {
    pickingOrigin = origin;
    notifyListeners();
  }

  void selectMapPoint(LatLng point) {
    if (pickingOrigin) {
      pickingOrigin = false;
      setPlannedOrigin(point);
    } else {
      selectDestination(point);
    }
  }

  StreamSubscription<Position>? _subscription;
  static const _fixLifetime = Duration(seconds: 10);
  GpsStatus _gpsStatus = GpsStatus.searching;
  DateTime? _lastFixTime;
  Position? _fix;
  Timer? _fixExpiry;
  LatLng? destination;
  RoadRoute? route;
  String? notice;
  bool locating = false;
  bool calculating = false;
  bool following = true;
  bool offRoute = false;
  bool imported = false;
  bool openingRoute = false;
  bool voiceEnabled = false;
  bool _changingVoice = false;
  RouteStep? _lastSpoken;
  final _spokenUserNotes = <RouteStep>{};
  int _maxUserNoteLead = 0;
  int _requestId = 0;
  DateTime? _lastCalculation;
  bool _rerouteAttempted = false;
  int _badFixes = 0;
  bool _disposed = false;
  double _heading = 0;
  double _progress = 0;
  double? _lastGpxMatch;
  ({GpxReturnTarget lastValid, GpxReturnTarget? forward})? _gpxReturnTargets;
  GpxReturnTarget? _gpxReturnTarget;

  GpsStatus get gpsStatus =>
      _fix != null && DateTime.now().difference(_fix!.timestamp) >= _fixLifetime
      ? GpsStatus.lost
      : _gpsStatus;
  bool get accurate => gpsStatus == GpsStatus.ready;
  bool get suspectedOffRoute => accurate && _badFixes != 0 && !offRoute;
  bool get _guidancePaused => !accurate || offRoute || suspectedOffRoute;
  LatLng? get position =>
      accurate ? LatLng(_fix!.latitude, _fix!.longitude) : null;
  double get speedKmh => accurate && _fix!.speed.isFinite && _fix!.speed <= 90
      ? math.max(0, _fix!.speed * 3.6)
      : 0;
  double get heading => _heading;

  GpxReturnOptions? get gpxReturn {
    final targets = _gpxReturnTargets;
    if (targets == null) return null;
    final current = position;
    if (current == null) return null;
    final last = GpxReturnGuidance(targets.lastValid, current);
    final forwardTarget = targets.forward;
    final forward = forwardTarget == null
        ? null
        : GpxReturnGuidance(forwardTarget, current);
    return (
      lastValid: last,
      forward: forward,
      selected: switch (_gpxReturnTarget?.kind) {
        GpxReturnKind.forward => forward,
        GpxReturnKind.lastValid || GpxReturnKind.start => last,
        null => null,
      },
    );
  }

  /// Tapping the active option again allows automatic re-entry anywhere.
  void selectGpxReturn(GpxReturnKind kind) {
    final targets = _gpxReturnTargets;
    if (targets == null || !accurate) return;
    final target = kind == targets.lastValid.kind
        ? targets.lastValid
        : kind == GpxReturnKind.forward
        ? targets.forward
        : null;
    if (target == null) return;
    _gpxReturnTarget = _gpxReturnTarget == target ? null : target;
    notifyListeners();
  }

  void _clearGpxReturn() {
    _gpxReturnTargets = null;
    _gpxReturnTarget = null;
  }

  double? get remaining => route == null || (navigating && _guidancePaused)
      ? null
      : math.max(0, route!.distanceMeters - _progress);
  bool get arrived => _arrived;

  bool get _atDestination {
    final currentPosition = position;
    final target = destination;
    return currentPosition != null &&
        target != null &&
        accurate &&
        _fix!.accuracy <= 25 &&
        !_guidancePaused &&
        (remaining ?? double.infinity) <= 35 &&
        pointDistance(currentPosition, target) <= 45;
  }

  RouteStep? get maneuver {
    final current = route;
    if (!navigating || current == null || _guidancePaused || arrived) {
      return null;
    }
    for (final step in current.steps) {
      if (step.atMeters + 15 >= _progress) return step;
    }
    return null;
  }

  double get distanceToManeuver =>
      math.max(0, (maneuver?.atMeters ?? _progress) - _progress);

  bool keepScreenOn = true;
  LatLng? mapFocus;
  LatLng mapCenter = const LatLng(-16.3989, -71.5350);

  void focusMap(LatLng target) {
    following = false;
    mapFocus = LatLng(target.latitude, target.longitude);
    notifyListeners();
  }

  Future<void> _screenFlag() async {
    try {
      await navigationChannel.invokeMethod<void>(
        'routeKeepAwake',
        navigating && keepScreenOn,
      );
    } catch (_) {}
  }

  void setKeepScreenOn(bool value) {
    keepScreenOn = value;
    unawaited(_screenFlag());
  }

  String _spokenInstruction(RouteStep step) {
    final distance = (math.max(0, step.atMeters - _progress) / 10).round() * 10;
    final lead = distance >= 20 ? 'En $distance metros. ' : '';
    final street = step.street.isEmpty ? '' : '. Por ${step.street}';
    return '$lead${step.instruction}$street';
  }

  void _announceGuidance(RoadRoute current, {required bool arriving}) {
    if (!voiceEnabled || _guidancePaused || (!navigating && !arriving)) return;

    final generatedLead = math.max(35, speedKmh / 3.6 * 6);
    final lookahead = math.max(generatedLead, _maxUserNoteLead);
    var consideredGenerated = arriving;
    String? first;
    StringBuffer? batch;
    for (final step in current.steps) {
      final distance = step.atMeters - _progress;
      if (distance < -15) continue;
      if (!arriving && distance > lookahead) break;
      final lead = step.leadMeters;
      if (lead != null) {
        // Tracking can end inside the destination radius before a final
        // note reaches its configured lead.
        if ((!arriving && distance > lead) || !_spokenUserNotes.add(step)) {
          continue;
        }
      } else {
        if (consideredGenerated) continue;
        consideredGenerated = true;
        if (step == _lastSpoken || distance > generatedLead) continue;
        _lastSpoken = step;
      }

      final instruction = _spokenInstruction(step);
      if (first == null) {
        first = instruction;
      } else {
        // Native speech replaces queued utterances. Submit instructions that
        // become due on the same fix together.
        (batch ??= StringBuffer(first))
          ..write('. ')
          ..write(instruction);
      }
    }
    if (first != null) unawaited(_speak(batch?.toString() ?? first));
  }

  Future<void> repeatGuidance() async {
    if (maneuver == null || !await enableCopilotVoice()) return;
    // Voice initialization may finish after the fix, route or trip changed.
    final step = maneuver;
    if (step != null) {
      await _speak(_spokenInstruction(step));
    }
  }

  Future<void> _speak(String instruction) async {
    try {
      await speakCopilot(instruction);
    } catch (_) {
      // An unavailable voice engine must not interrupt navigation.
    }
  }

  Future<void> _stopVoice() async {
    try {
      await stopCopilotVoice();
    } catch (_) {
      // Navigation remains paused even if the audio engine has gone away.
    }
  }

  void _pauseVoice() {
    _lastSpoken = null;
    if (navigating) unawaited(_stopVoice());
  }

  void _cancelCalculation() {
    if (!calculating) return;
    _requestId++;
    calculating = false;
  }

  void _invalidateFix(GpsStatus status) {
    if (_gpsStatus == GpsStatus.ready && !offRoute && _badFixes == 0) {
      _pauseVoice();
    }
    _fixExpiry?.cancel();
    _fixExpiry = null;
    _fix = null;
    _gpsStatus = status;
    _badFixes = 0;
    _silence();
    if (navigating) _cancelCalculation();
  }

  void _locationDisconnected() {
    if (_disposed) return;
    final previous = _subscription;
    _subscription = null;
    unawaited(previous?.cancel());
    _invalidateFix(GpsStatus.disconnected);
    if (navigating) unawaited(_routeNotification());
    notifyListeners();
  }

  Future<void> _startLocationForRoute() async {
    final previous = _subscription;
    _subscription = null;
    await previous?.cancel();
    if (!_disposed && navigating) await locate();
  }

  Future<void> locate() async {
    following = true;
    if (_subscription != null || locating) {
      notifyListeners();
      return;
    }
    locating = true;
    notice = null;
    notifyListeners();
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (_disposed) return;
      if (!serviceEnabled) {
        notice = _strings.gpsEnable;
        _invalidateFix(GpsStatus.disconnected);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (_disposed) return;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        notice = _strings.gpsPermission;
        _invalidateFix(GpsStatus.disconnected);
        return;
      }
      if (_disposed) return;
      final strings = _strings;
      _subscription =
          Geolocator.getPositionStream(
            locationSettings:
                defaultTargetPlatform == TargetPlatform.android && navigating
                ? AndroidSettings(
                    accuracy: LocationAccuracy.bestForNavigation,
                    intervalDuration: const Duration(seconds: 1),
                    foregroundNotificationConfig: ForegroundNotificationConfig(
                      notificationTitle: strings.routeGpsActive,
                      notificationText: strings.routeGpsBackground,
                      notificationChannelName: strings.routeGpsChannel,
                      notificationIcon: const AndroidResource(
                        name: 'rally_mark',
                      ),
                      enableWakeLock: true,
                      setOngoing: true,
                    ),
                  )
                : const LocationSettings(
                    accuracy: LocationAccuracy.bestForNavigation,
                  ),
          ).listen(
            acceptPosition,
            onError: (Object _) => _locationDisconnected(),
            onDone: _locationDisconnected,
          );
    } catch (_) {
      if (!_disposed) {
        notice = _strings.gpsStartFailed;
        _invalidateFix(GpsStatus.disconnected);
        if (navigating) unawaited(_routeNotification());
      }
    } finally {
      if (!_disposed && navigating && _gpsStatus == GpsStatus.disconnected) {
        unawaited(_routeNotification());
      }
      locating = false;
      if (!_disposed) notifyListeners();
    }
  }

  void acceptPosition(Position fix) {
    if (_disposed) return;
    final age = DateTime.now().difference(fix.timestamp);
    if (age >= _fixLifetime) {
      if (_gpsStatus != GpsStatus.searching) return;
      _invalidateFix(GpsStatus.lost);
      if (navigating) unawaited(_routeNotification());
      notifyListeners();
      return;
    }
    if (age < -_fixLifetime ||
        (_lastFixTime != null && !fix.timestamp.isAfter(_lastFixTime!))) {
      return;
    }
    _lastFixTime = fix.timestamp;
    final validCoordinates =
        fix.latitude.abs() <= 90 && fix.longitude.abs() <= 180;
    if (!validCoordinates || !(fix.accuracy >= 0 && fix.accuracy <= 50)) {
      _invalidateFix(GpsStatus.inaccurate);
      _fix = fix;
      _scheduleFixExpiry(age);
      if (validCoordinates) _tracker?.update(fix, offRoute: offRoute);
      if (navigating) unawaited(_routeNotification());
      notifyListeners();
      return;
    }
    _fix = fix;
    _gpsStatus = GpsStatus.ready;
    _scheduleFixExpiry(age);
    if (fix.speed >= 1 && fix.heading.isFinite && fix.heading >= 0) {
      _heading = fix.heading;
    }
    final current = route;
    if (navigating && current != null && accurate) {
      final point = LatLng(fix.latitude, fix.longitude);
      final tolerance = math.max(45, fix.accuracy * 1.5);
      final target = _gpxReturnTarget;
      // While aiming for a named re-entry point, don't resume on a different
      // section of the track that the driver happens to cross on the way.
      var match =
          target != null && pointDistance(point, target.point) > tolerance
          ? null
          : current.match(
              point,
              lastDistance: target?.alongMeters ?? _progress,
            );
      if (imported &&
          target == null &&
          match != null &&
          match.lateralMeters > tolerance) {
        // The continuity bias can prefer a previous segment over a genuine
        // re-entry farther along a winding track.
        match = current.match(point);
      }
      if (match == null || match.lateralMeters > tolerance) {
        if (!offRoute && _badFixes == 0) _pauseVoice();
        _badFixes++;
        offRoute = offRoute || _badFixes >= 3;
        if (imported && offRoute) {
          _gpxReturnTargets ??= gpxReturnTargets(current, point, _lastGpxMatch);
        }
        if (!imported &&
            offRoute &&
            !_rerouteAttempted &&
            speedKmh >= 3.6 &&
            !calculating &&
            (_lastCalculation == null ||
                DateTime.now().difference(_lastCalculation!) >=
                    const Duration(seconds: 25))) {
          unawaited(calculate());
        }
      } else {
        _badFixes = 0;
        if (_rerouteAttempted) {
          _cancelCalculation();
          _rerouteAttempted = false;
          notice = null;
        }
        if (imported) {
          _lastGpxMatch = match.alongMeters;
          if (offRoute) _clearGpxReturn();
        }
        _progress = imported && offRoute
            ? match.alongMeters
            : math.max(_progress, match.alongMeters);
        offRoute = false;
      }
    }
    final tracker = _tracker;
    if (tracker != null) {
      tracker.update(fix, offRoute: offRoute);
      if (_atDestination) {
        _arrived = true;
        _endTrip(completed: true);
        _cancelCalculation();
      } else {
        final elapsedSeconds = tracker.snapshot().elapsed.inSeconds;
        if (elapsedSeconds - _lastCheckpoint >= 30) {
          _lastCheckpoint = elapsedSeconds;
          unawaited(_saveTrip(tracker.record()));
        }
        if (chimeEnabled) {
          final wasActive = _chimeGate.active;
          final active = _chimeGate.update(fix);
          if (active || wasActive) unawaited(_sound(active));
        }
      }
    }
    if (current != null) {
      _announceGuidance(current, arriving: tracker != null && _arrived);
    }
    if (navigating) unawaited(_routeNotification());
    notifyListeners();
  }

  void _scheduleFixExpiry(Duration age) {
    _fixExpiry?.cancel();
    // A future-dated fix must never extend the silence timeout.
    _fixExpiry = Timer(age.isNegative ? _fixLifetime : _fixLifetime - age, () {
      if (_disposed) return;
      _invalidateFix(GpsStatus.lost);
      if (navigating) unawaited(_routeNotification());
      notifyListeners();
    });
  }

  Future<void> toggleVoice() async {
    if (_changingVoice) return;
    _changingVoice = true;
    try {
      if (voiceEnabled) {
        voiceEnabled = false;
        await stopCopilotVoice();
      } else {
        voiceEnabled = await enableCopilotVoice();
        if (!voiceEnabled) {
          notice = _strings.installVoiceHint;
        }
      }
    } catch (_) {
      notice = _strings.copilotStartFailed;
    } finally {
      _changingVoice = false;
      if (!_disposed) notifyListeners();
    }
  }

  void stopFollowing() {
    if (!following) return;
    following = false;
    notifyListeners();
  }

  void setPlannedOrigin(LatLng? point) {
    if (navigating || route != null || openingRoute || calculating) return;
    plannedOrigin = point;
    notifyListeners();
  }

  void selectDestination(LatLng point) {
    if (route != null || openingRoute) return;
    final origin = plannedOrigin;
    clear();
    plannedOrigin = origin;
    destination = point;
    following = false;
    notifyListeners();
  }

  Future<void> importTrack() => _loadLocalRoute(() async {
    final result = await openGpx();
    return result == null ? null : (route: result, fromGpx: true);
  }, persist: true);

  Future<void> restoreLastRoute() => _loadLocalRoute(loadRoute);

  Future<void> _loadLocalRoute(
    Future<({RoadRoute route, bool fromGpx})?> Function() read, {
    bool persist = false,
  }) async {
    if (openingRoute || calculating || route != null) return;
    openingRoute = true;
    final requestId = ++_requestId;
    notifyListeners();
    try {
      final result = await read();
      if (_disposed || requestId != _requestId) return;
      if (result == null) {
        if (!persist) notice = _strings.routeNotSavedYet;
        return;
      }
      _preview(result.route, fromGpx: result.fromGpx);
      if (persist) await saveRoute(result.route, fromGpx: true);
    } catch (error) {
      if (_disposed || requestId != _requestId) return;
      notice = error is FormatException
          ? error.message
          : _strings.routeOpenFailed;
    } finally {
      if (!_disposed && requestId == _requestId) {
        openingRoute = false;
        notifyListeners();
      }
    }
  }

  Future<void> calculate() async {
    final rerouting = navigating;
    final origin = rerouting ? position : plannedOrigin ?? position;
    final target = destination;
    if (target == null ||
        calculating ||
        openingRoute ||
        imported ||
        (rerouting && !offRoute)) {
      return;
    }
    if (origin == null || ((rerouting || plannedOrigin == null) && !accurate)) {
      notice = _strings.gpsPreciseNeeded;
      notifyListeners();
      return;
    }
    final requestId = ++_requestId;
    if (rerouting) {
      _lastCalculation = DateTime.now();
      _rerouteAttempted = true;
    }
    calculating = true;
    notice = null;
    notifyListeners();
    try {
      final fetched = await _requestRoute(origin, target);
      if (_disposed || requestId != _requestId) return;
      final result = await addPaceNotes(fetched);
      if (_disposed || requestId != _requestId) return;
      if (rerouting) {
        final latest = position;
        if (latest == null) return;
        final match = result.match(latest);
        if (match.lateralMeters > math.max(45, _fix!.accuracy * 1.5)) {
          notice = _strings.rerouteOnlineFailed;
          return;
        }
        route = result;
        _tracker?.rerouted();
        _lastSpoken = null;
        _progress = match.alongMeters;
        _badFixes = 0;
        _rerouteAttempted = false;
        offRoute = false;
        following = true;
      } else {
        _preview(result, fromGpx: false);
      }
      try {
        await saveRoute(result, fromGpx: false);
      } catch (_) {
        if (!_disposed && requestId == _requestId) {
          notice = _strings.routeSaveFailed;
        }
      }
    } catch (error) {
      if (_disposed || requestId != _requestId) return;
      notice = rerouting
          ? _strings.rerouteOnlineFailed
          : error is FormatException
          ? error.message
          : _strings.routeConnectionFailed;
    } finally {
      if (!_disposed && requestId == _requestId) {
        calculating = false;
        if (rerouting && navigating) unawaited(_routeNotification());
        notifyListeners();
      }
    }
  }

  void _preview(RoadRoute value, {required bool fromGpx}) {
    route = value;
    imported = fromGpx;
    destination = value.points.last;
    _arrived = false;
    following = false;
    _lastSpoken = null;
    _progress = 0;
    _lastGpxMatch = null;
    _clearGpxReturn();
    _badFixes = 0;
    _rerouteAttempted = false;
    offRoute = false;
    notice = null;
  }

  Future<void> openSaved(RoadRoute value, {required bool fromGpx}) async {
    if (navigating || calculating || openingRoute) return;
    _requestId++;
    _preview(value, fromGpx: fromGpx);
    notifyListeners();
  }

  Future<RoadRoute?> updateGpxNotes(
    RoadRoute source,
    List<RouteStep> steps,
  ) async {
    final current = route;
    // The open roadbook retains its starting route and shares its geometry
    // with replacements created by earlier edits.
    if (!imported ||
        navigating ||
        current == null ||
        !identical(current.points, source.points)) {
      return null;
    }
    final updated = current.withSteps(steps);
    await saveRoute(updated, fromGpx: true);
    if (_disposed || !identical(route, current)) return null;
    route = updated;
    notifyListeners();
    return updated;
  }

  Future<void> _routeNotification({bool requestPermission = false}) async {
    try {
      if (requestPermission) {
        await navigationChannel.invokeMethod<void>(
          'routeNotificationPermission',
        );
      }
      if (!navigating) {
        await navigationChannel.invokeMethod<void>('routeNotification', {});
        return;
      }
      final strings = _strings;
      final next = maneuver;
      final (title, detail) = switch (gpsStatus) {
        GpsStatus.searching => (strings.gpsSearching, notice),
        GpsStatus.inaccurate => (strings.gpsInaccurate, null),
        GpsStatus.lost => (strings.gpsLost, null),
        GpsStatus.disconnected => (
          strings.gpsDisconnected,
          notice ?? strings.gpsReconnect,
        ),
        GpsStatus.ready when offRoute => (
          strings.offRoute,
          notice ??
              (imported ? strings.returnToGpx : strings.onlineRerouteHint),
        ),
        GpsStatus.ready when suspectedOffRoute => (
          strings.checkingRoutePosition,
          null,
        ),
        GpsStatus.ready => (
          next?.instruction ?? strings.routeInProgress,
          next == null
              ? null
              : [
                  distanceLabel((distanceToManeuver / 50).ceil() * 50.0),
                  ?(next.street.isEmpty ? null : next.street),
                ].join(' · '),
        ),
      };
      await navigationChannel.invokeMethod<void>('routeNotification', {
        'title': title,
        'detail': ?detail,
      });
    } catch (_) {
      // Notification permission or Android availability never controls guidance.
    }
  }

  void startGuidance() {
    if (route == null ||
        navigating ||
        _arrived ||
        calculating ||
        openingRoute) {
      return;
    }
    _invalidateFix(GpsStatus.searching);
    _tracker = TripTracker(DateTime.now());
    unawaited(_routeNotification(requestPermission: true));
    _lastCheckpoint = 0;
    _lastCalculation = null;
    _lastSpoken = null;
    _spokenUserNotes.clear();
    _maxUserNoteLead = 0;
    for (final step in route!.steps) {
      _maxUserNoteLead = math.max(_maxUserNoteLead, step.leadMeters ?? 0);
    }
    following = true;
    notice = null;
    unawaited(_screenFlag());
    unawaited(_startLocationForRoute());
    notifyListeners();
  }

  Future<void> _restoreChime() async {
    try {
      final value = await tripStore.loadChime();
      if (!_disposed && !_chimeChanged) {
        chimeEnabled = value;
        notifyListeners();
      }
    } catch (_) {
      // Disabled is the safe default if Android storage is unavailable.
    }
  }

  Future<void> setChimeEnabled(bool enabled) async {
    _chimeChanged = true;
    chimeEnabled = enabled;
    if (!enabled) _silence();
    notifyListeners();
    try {
      await tripStore.saveChime(enabled);
    } catch (_) {
      if (!_disposed) {
        notice = _strings.chimeSaveFailed;
        notifyListeners();
      }
    }
  }

  Future<void> _sound(bool active) async {
    try {
      await tripStore.sound(active);
    } catch (_) {
      // A missing audio device must not interrupt navigation.
    }
  }

  void _silence() {
    if (_chimeGate.active) unawaited(_sound(false));
    _chimeGate.reset();
  }

  Future<void> _saveTrip(TripRecord record) async {
    try {
      await tripStore.write(record);
    } catch (_) {
      if (!_disposed) {
        notice = _strings.tripSaveFailed;
        notifyListeners();
      }
    }
  }

  void _endTrip({required bool completed}) {
    final tracker = _tracker;
    _tracker = null;
    _silence();
    if (tracker == null) return;
    unawaited(_stopVoice());
    final previous = _subscription;
    _subscription = null;
    unawaited(previous?.cancel());
    unawaited(_screenFlag());
    unawaited(_routeNotification());
    _justFinished = tracker.record(completed: completed);
    unawaited(_saveTrip(_justFinished!));
  }

  void clear() {
    _requestId++;
    _endTrip(completed: false);
    _arrived = false;
    plannedOrigin = null;
    openingRoute = false;
    _lastSpoken = null;
    imported = false;
    destination = null;
    route = null;
    notice = null;
    calculating = false;
    offRoute = false;
    _badFixes = 0;
    _rerouteAttempted = false;
    _lastGpxMatch = null;
    _clearGpxReturn();
    _progress = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _endTrip(completed: false);
    _subscription?.cancel();
    _fixExpiry?.cancel();
    super.dispose();
  }
}
