import 'dart:io';
import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart';

const maxPackBytes = 50000000;
const maxPackTiles = 3000;
const maxPackZoom = 14;
const defaultMapCenter = LatLng(-16.3989, -71.5350);

/// Inclusive tile coverage of the selected square, clipped to Web Mercator.
class PackArea {
  PackArea(this.center, this.radiusKm) {
    final lat = center.latitude.clamp(-85.05, 85.05);
    final dLat = radiusKm / 111.195;
    final dLng = dLat / math.cos(lat * math.pi / 180);
    bounds = LatLngBounds(
      southwest: LatLng((lat - dLat).clamp(-85.0511, 85.0511),
          (center.longitude - dLng).clamp(-180.0, 180.0)),
      northeast: LatLng((lat + dLat).clamp(-85.0511, 85.0511),
          (center.longitude + dLng).clamp(-180.0, 180.0)),
    );
  }

  final LatLng center;
  final int radiusKm;
  late final LatLngBounds bounds;

  Iterable<String> tiles(int maxZoom) sync* {
    for (var z = 0; z <= maxZoom; z++) {
      final n = 1 << z;
      int x(double longitude) => ((longitude + 180) * n / 360).floor().clamp(0, n - 1);
      int y(double latitude) {
        final r = latitude * math.pi / 180;
        return ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) * n / 2)
            .floor().clamp(0, n - 1);
      }
      final left = x(bounds.southwest.longitude);
      final right = x(bounds.northeast.longitude);
      final top = y(bounds.northeast.latitude);
      final bottom = y(bounds.southwest.latitude);
      for (var column = left; column <= right; column++) {
        for (var row = top; row <= bottom; row++) {
          yield '$z/$column/$row';
        }
      }
    }
  }
}

const _fontFamilies = ['Noto Sans Regular', 'Noto Sans Italic', 'Noto Sans Bold'];
// Spanish and Western European street names, extended Latin and punctuation.
const _glyphRanges = ['0-255', '256-511', '512-767', '7680-7935', '8192-8447'];

typedef PackResource = ({String path, Uri url, bool tile});

class OfflinePack {
  OfflinePack({required this.directory, required this.area, required this.name,
    required this.tileTemplate, required this.glyphTemplate, required this.maxZoom});

  factory OfflinePack.fromJson(Directory directory, Map<String,dynamic> data) {
    final zoom = data['zoom'] as int;
    final radius = data['radius'] as int;
    final lat = (data['lat'] as num).toDouble();
    final lng = (data['lng'] as num).toDouble();
    if (zoom < 0 || zoom > maxPackZoom || ![1, 3, 6].contains(radius) ||
        !lat.isFinite || lat.abs() > 90 || !lng.isFinite || lng.abs() > 180) {
      throw const FormatException('Área dañada.');
    }
    return OfflinePack(directory: directory, name: data['name'] as String,
      area: PackArea(LatLng(lat, lng), radius), tileTemplate: data['tiles'] as String,
      glyphTemplate: data['glyphs'] as String, maxZoom: zoom);
  }

  final Directory directory;
  final PackArea area;
  final String name;
  final String tileTemplate;
  final String glyphTemplate;
  final int maxZoom;
  int completed = 0;
  int bytes = 0;
  bool ready = false;
  bool tooLarge = false;
  LatLng get center => area.center;
  double get initialZoom => switch (area.radiusKm) {1 => 15.0, 3 => 13.5, _ => 12.5};
  String get id => directory.uri.pathSegments.where((s) => s.isNotEmpty).last;

  Map<String,Object> toJson() => {'name': name, 'lat': center.latitude,
    'lng': center.longitude,'radius': area.radiusKm, 'tiles':tileTemplate,
    'glyphs':glyphTemplate, 'zoom':maxZoom};

  late final List<PackResource> resources = [
    for (final font in _fontFamilies)
      for (final range in _glyphRanges)
        (path: 'fonts/$font/$range.pbf', url: Uri.parse(glyphTemplate
          .replaceAll('{fontstack}', Uri.encodeComponent(font)).replaceAll('{range}', range)), tile: false),
    for (final xyz in area.tiles(maxZoom))
      (path: 'tiles/$xyz.pbf', url: _tileUrl(xyz), tile: true),
  ];

  Uri _tileUrl(String xyz) {
    final parts = xyz.split('/');
    return Uri.parse(tileTemplate.replaceAll('{z}', parts[0])
        .replaceAll('{x}', parts[1]).replaceAll('{y}', parts[2]));
  }

  /// Keep RallyNav's palette and overlays, changing only where bytes come from.
  void applyTo(Map<String, dynamic> style) {
    final osm = style['sources']['osm'] as Map<String, dynamic>;
    final local = directory.uri.toString();
    final box = area.bounds;
    osm.remove('url');
    osm['tiles'] = ['${local}tiles/{z}/{x}/{y}.pbf'];
    osm['minzoom'] = 0;
    osm['maxzoom'] = maxZoom;
    osm['bounds'] = [box.southwest.longitude, box.southwest.latitude,
      box.northeast.longitude, box.northeast.latitude];
    style['glyphs'] = '${local}fonts/{fontstack}/{range}.pbf';
  }
}
