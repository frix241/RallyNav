import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show PlatformException, rootBundle;
import 'package:maplibre_gl/maplibre_gl.dart';

import '../theme/palette.dart';
import '../nav/session.dart';
import 'navigation_layers.dart';
import 'poi_icons.dart';

Future<String> buildRallyMapStyle(
  MapPalette palette, {
  required bool buildings,
}) async {
  final template = await rootBundle.loadString('assets/map-style.json');
  final style = jsonDecode(palette.apply(template)) as Map<String, dynamic>;

  (style['layers'] as List).firstWhere(
    (l) => l['id'] == 'relief',
  )['layout']['visibility'] = buildings
      ? 'visible'
      : 'none';
  final sources = style['sources'] as Map<String, dynamic>;
  for (final id in ['route', 'notes', 'vehicle']) {
    sources[id] = {
      'type': 'geojson',
      'data': {'type': 'FeatureCollection', 'features': []},
    };
  }

  (style['layers'] as List).addAll(
    ownLayers(palette.routeCasing, palette.badgeRing),
  );
  return jsonEncode(style);
}

/// Mapa vectorial con el estilo de RallyNav: calles con jerarquía, POIs con
/// icono propio, trazada y badges de roadbook.
class VectorMap extends StatefulWidget {
  const VectorMap({
    super.key,
    required this.palette,
    required this.session,
    required this.car,
    required this.buildings,
  });

  final String car;
  final bool buildings;
  final MapPalette palette;
  final NavigationSession session;

  @override
  State<VectorMap> createState() => _VectorMapState();
}

class _VectorMapState extends State<VectorMap> {
  MapLibreMapController? _controller;
  Future<String>? _style;
  double _iconScale = 3;
  bool _loaded = false;
  bool _updating = false;
  bool _pending = false;
  Object? _shownRoute;
  LatLng? _shownDestination;
  LatLng? _shownOrigin;
  LatLng? _shownReturnPoint;
  LatLng? _cameraTarget;
  LatLng? _openedArea;
  Timer? _headingAnimation;
  double? _shownHeading;
  double? _targetHeading;

  @override
  void initState() {
    super.initState();
    _style = buildRallyMapStyle(widget.palette, buildings: widget.buildings);
    widget.session.addListener(_scheduleSync);
  }

  @override
  void didUpdateWidget(VectorMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.palette != widget.palette ||
        oldWidget.buildings != widget.buildings) {
      _loaded = false;
      _style = buildRallyMapStyle(widget.palette, buildings: widget.buildings);
    } else if (oldWidget.car != widget.car && _loaded) {
      _uploadCar();
    }
  }

  Future<void> _uploadCar() async {
    final controller = _controller;
    final asset = widget.car;
    final data = await rootBundle.load(asset);
    if (mounted && controller == _controller && asset == widget.car) {
      await controller?.addImage(
        'rally-car',
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        false,
        5,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _iconScale = MediaQuery.of(context).devicePixelRatio;
  }

  Future<void> _uploadImages() async {
    final controller = _controller;
    if (controller == null) return;
    final icons = await PoiIcons.build(widget.palette, 20 * _iconScale);
    for (final entry in icons.entries) {
      await controller.addImage(entry.key, entry.value, false, _iconScale);
    }
    await _uploadCar();
    if (!mounted || controller != _controller) return;

    if (!mounted || controller != _controller) return;
    _loaded = true;
    _shownRoute = null;
    _shownDestination = null;
    _shownOrigin = null;
    _shownReturnPoint = null;
    _cameraTarget = null;
    _scheduleSync();
  }

  static Map<String, Object> _features(List<Map<String, Object>> list) => {
    'type': 'FeatureCollection',
    'features': list,
  };

  static Map<String, Object> _point(
    LatLng point,
    Map<String, Object> properties,
  ) => {
    'type': 'Feature',
    'properties': properties,
    'geometry': {
      'type': 'Point',
      'coordinates': [point.longitude, point.latitude],
    },
  };

  void _turnVehicle(double heading) {
    if (heading == _targetHeading) return;
    final previous = _shownHeading ?? heading;
    final delta = ((heading - previous + 540) % 360) - 180;
    if (delta.abs() < 2) {
      _shownHeading ??= heading;
      return;
    }
    _targetHeading = heading;
    _headingAnimation?.cancel();
    final start = Stopwatch()..start();
    _headingAnimation = Timer.periodic(const Duration(milliseconds: 32), (
      timer,
    ) {
      final t = (start.elapsedMilliseconds / 240).clamp(0.0, 1.0);
      _shownHeading = (previous + delta * (1 - (1 - t) * (1 - t)) + 360) % 360;
      if (t == 1) timer.cancel();
      unawaited(_scheduleSync());
    });
  }

  Future<void> _scheduleSync() async {
    _pending = true;
    if (_updating) return;
    _updating = true;
    try {
      while (mounted && _loaded && _pending) {
        _pending = false;
        final controller = _controller;
        if (controller == null) break;
        final session = widget.session;
        final route = session.route;
        final destination = session.destination;
        final position = session.position;
        if (session.mapFocus case final target?
            when !session.following && !identical(_openedArea, target)) {
          _openedArea = target;
          await controller.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: target, zoom: 14.2),
            ),
          );
        }
        if (_shownRoute != route) {
          _shownRoute = route;
          await controller.setGeoJsonSource(
            'route',
            _features([
              if (route != null)
                {
                  'type': 'Feature',
                  'properties': <String, Object>{},
                  'geometry': {
                    'type': 'LineString',
                    'coordinates': [
                      for (final p in route.points) [p.longitude, p.latitude],
                    ],
                  },
                },
            ]),
          );
          if (route != null && !session.following) {
            var south = route.points.first.latitude;
            var north = south;
            var west = route.points.first.longitude;
            var east = west;
            for (final point in route.points.skip(1)) {
              south = math.min(south, point.latitude);
              north = math.max(north, point.latitude);
              west = math.min(west, point.longitude);
              east = math.max(east, point.longitude);
            }
            await controller.animateCamera(
              CameraUpdate.newLatLngBounds(
                LatLngBounds(
                  southwest: LatLng(south, west),
                  northeast: LatLng(north, east),
                ),
                left: 48,
                right: 48,
                top: 80,
                bottom: 160,
              ),
            );
          }
        }
        final origin = session.plannedOrigin;
        final returnPoint = session.gpxReturn?.selected?.point;
        if (_shownDestination != destination ||
            _shownOrigin != origin ||
            _shownReturnPoint != returnPoint) {
          _shownReturnPoint = returnPoint;
          _shownOrigin = origin;
          _shownDestination = destination;
          await controller.setGeoJsonSource(
            'notes',
            _features([
              if (origin != null)
                _point(origin, {
                  'label': 'A',
                  'color': '#375B58',
                  'radius': 9,
                  'halo': 11,
                }),
              if (destination != null)
                _point(destination, {
                  'label': 'F',
                  'color': '#BC362B',
                  'radius': 10,
                  'halo': 12,
                }),
              if (returnPoint != null)
                _point(returnPoint, {
                  'label': '↩',
                  'color': '#92541D',
                  'radius': 12,
                  'halo': 15,
                }),
            ]),
          );
        }
        if (position != null) _turnVehicle(session.heading);
        await controller.setGeoJsonSource(
          'vehicle',
          _features([
            if (position != null)
              _point(position, {'heading': _shownHeading ?? session.heading}),
          ]),
        );
        if (!session.following) _cameraTarget = null;
        if (session.following &&
            position != null &&
            position != _cameraTarget) {
          _cameraTarget = position;
          final zoom = route == null
              ? 16.5
              : session.speedKmh < 35
              ? 18.5
              : 17.5;
          await controller.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(
                target: position,
                zoom: zoom,
                tilt: widget.buildings ? 38 : 0,
              ),
            ),
          );
        }
      }
    } on PlatformException catch (error) {
      if (mounted && _loaded) debugPrint('MapLibre: ${error.message}');
    } finally {
      _updating = false;
    }
  }

  @override
  void dispose() {
    _headingAnimation?.cancel();
    widget.session.removeListener(_scheduleSync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _style,
      builder: (context, snapshot) {
        final style = snapshot.data;
        if (style == null) {
          return ColoredBox(color: Color(widget.palette.background));
        }
        return MapLibreMap(
          key: ValueKey(style.hashCode),
          styleString: style,
          initialCameraPosition: CameraPosition(
            target: widget.session.position ?? const LatLng(-16.3989, -71.5350),
            zoom: 14.1,
          ),
          onCameraIdle: () {
            final center = _controller?.cameraPosition?.target;
            if (center != null) widget.session.mapCenter = center;
          },
          onMapLongClick: (_, point) => widget.session.selectMapPoint(point),
          onCameraMoveStarted: (reason) {
            if (reason == CameraMoveReason.gesture) {
              widget.session.stopFollowing();
            }
          },
          logoEnabled: false,
          attributionEnabled: false,
          compassEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: widget.buildings,
          onMapCreated: (controller) => _controller = controller,
          onStyleLoadedCallback: _uploadImages,
        );
      },
    );
  }
}
