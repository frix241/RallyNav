/// Paletas del mapa vectorial. Un solo estilo (`assets/map-style.json`) se
/// colorea con estos valores, así que claro, oscuro y manga comparten capas y
/// sólo cambian los tokens.
class MapPalette {
  final int background;
  final int park;
  final int water;
  final int waterLine;
  final int building;
  final int buildingLine;
  final int landuse;
  final int roadCasing;
  final int roadMajor;
  final int roadMid;
  final int roadMinor;
  final int rail;
  final int label;
  final int labelHalo;
  final int roadLabel;
  final int waterLabel;
  final int poiFood;
  final int poiShop;
  final int poiTransit;
  final double widthScale;
  final double labelScale;

  const MapPalette({
    required this.background,
    required this.park,
    required this.water,
    required this.waterLine,
    required this.building,
    required this.buildingLine,
    required this.landuse,
    required this.roadCasing,
    required this.roadMajor,
    required this.roadMid,
    required this.roadMinor,
    required this.rail,
    required this.label,
    required this.labelHalo,
    required this.roadLabel,
    required this.waterLabel,
    required this.poiFood,
    required this.poiShop,
    required this.poiTransit,
    this.widthScale = 1,
    this.labelScale = 1,
  });

  bool get isDark => _luminance(background) < 0.4;

  /// Casing de la trazada: oscuro sobre mapa oscuro, blanco sobre claro.
  String get routeCasing => isDark ? '#0B0C0F' : '#FFFFFF';

  /// Aro de los badges de nota.
  String get badgeRing => isDark ? '#E9EAEE' : '#FFFFFF';

  /// Rellena la plantilla del estilo con esta paleta.
  String apply(String template) => template
      .replaceAll('__BG__', _hex(background))
      .replaceAll('__PARK__', _hex(park))
      .replaceAll('__WATER_LINE__', _hex(waterLine))
      .replaceAll('__WATER__', _hex(water))
      .replaceAll('__BUILDING_LINE__', _hex(buildingLine))
      .replaceAll('__BUILDING__', _hex(building))
      .replaceAll('__LANDUSE__', _hex(landuse))
      .replaceAll('__ROAD_CASING__', _hex(roadCasing))
      .replaceAll('__ROAD_MAJOR__', _hex(roadMajor))
      .replaceAll('__ROAD_MID__', _hex(roadMid))
      .replaceAll('__ROAD_MINOR__', _hex(roadMinor))
      .replaceAll('__RAIL__', _hex(rail))
      .replaceAll('__LABEL_HALO__', _hex(labelHalo))
      .replaceAll('__LABEL__', _hex(label))
      .replaceAll('__ROAD_LABEL__', _hex(roadLabel))
      .replaceAll('__WATER_LABEL__', _hex(waterLabel))
      .replaceAll('__WIDTH_SCALE__', widthScale.toString())
      .replaceAll('__LABEL_SCALE__', labelScale.toString());

  static const dark = MapPalette(
    background: 0xFF101114,
    park: 0xFF15201A,
    water: 0xFF101F27,
    waterLine: 0xFF1E333D,
    building: 0xFF191B1F,
    buildingLine: 0xFF22252B,
    landuse: 0xFF141619,
    roadCasing: 0xFF090A0C,
    roadMajor: 0xFF6B7380,
    roadMid: 0xFF454B54,
    roadMinor: 0xFF2F333B,
    rail: 0xFF2A2E35,
    label: 0xFFA9AFB9,
    labelHalo: 0xFF0E0F12,
    roadLabel: 0xFFB2B8C0,
    waterLabel: 0xFF4E7E92,
    poiFood: 0xFFE8A23C,
    poiShop: 0xFF4C9BE8,
    poiTransit: 0xFF9B8CE0,
  );

  static const light = MapPalette(
    background: 0xFFEFF1F4,
    park: 0xFFE2EDDD,
    water: 0xFFC9DFEC,
    waterLine: 0xFFADC8D8,
    building: 0xFFEAEBEE,
    buildingLine: 0xFFDDDFE4,
    landuse: 0xFFEFF0F2,
    roadCasing: 0xFFD4D8DF,
    roadMajor: 0xFFF6CE8A,
    roadMid: 0xFFFFFFFF,
    roadMinor: 0xFFFFFFFF,
    rail: 0xFFC4C9D1,
    label: 0xFF32373E,
    labelHalo: 0xFFFFFFFF,
    roadLabel: 0xFF6C7480,
    waterLabel: 0xFF4A7F96,
    poiFood: 0xFFD97706,
    poiShop: 0xFF2563EB,
    poiTransit: 0xFF7C3AED,
  );

  static const manga = MapPalette(
    background: 0xFFF2EEE2,
    park: 0xFFD9D6BD,
    water: 0xFFAEBEBC,
    waterLine: 0xFF778989,
    building: 0xFFC8BBA6,
    buildingLine: 0xFF796C61,
    landuse: 0xFFEFE9D9,
    roadCasing: 0xFF60574B,
    roadMajor: 0xFFFFFCF2,
    roadMid: 0xFFFFFCF2,
    roadMinor: 0xFFFFFCF2,
    rail: 0xFF6B6157,
    label: 0xFF362D26,
    labelHalo: 0xFFF2EEE2,
    roadLabel: 0xFF362D26,
    waterLabel: 0xFF5A6B69,
    poiFood: 0xFF7A5B3A,
    poiShop: 0xFF4A4A4A,
    poiTransit: 0xFF5B5B5B,
    widthScale: 2.15,
    labelScale: 1.15,
  );

  static String _hex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static double _luminance(int argb) {
    final r = ((argb >> 16) & 0xFF) / 255;
    final g = ((argb >> 8) & 0xFF) / 255;
    final b = (argb & 0xFF) / 255;
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }
}
