import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/palette.dart';

/// Iconos de punto de interés dibujados por código y subidos al estilo con
/// `addImage`. Mismo tratamiento que la referencia: disco blanco, símbolo en
/// color y sombra corta.
class PoiIcons {
  static const food = 'poi-food';
  static const shop = 'poi-shop';
  static const fuel = 'poi-fuel';
  static const parking = 'poi-parking';
  static const transit = 'poi-transit';
  static const hospital = 'poi-hospital';
  static const dot = 'poi-dot';

  static Future<Map<String, Uint8List>> build(
    MapPalette palette,
    double size,
  ) async {
    final entries = <String, int>{
      food: palette.poiFood,
      shop: palette.poiShop,
      fuel: palette.poiTransit,
      parking: palette.poiTransit,
      transit: palette.poiTransit,
      hospital: palette.poiShop,
      dot: palette.poiTransit,
    };
    final result = <String, Uint8List>{};
    for (final entry in entries.entries) {
      result[entry.key] = await _draw(
        size,
        Color(entry.value),
        _glyphFor(entry.key),
      );
    }
    return result;
  }

  static Future<Uint8List> carMarker(double size) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final s = size;
    final center = Offset(s / 2, s / 2);
    canvas.drawCircle(
      center.translate(0, s * 0.035),
      s * 0.40,
      Paint()..color = const Color(0x3D000000),
    );
    canvas.drawCircle(
      center,
      s * 0.40,
      Paint()..color = const Color(0xFF2F80ED),
    );
    final path = Path()
      ..moveTo(s * 0.50, s * 0.22)
      ..lineTo(s * 0.74, s * 0.74)
      ..lineTo(s * 0.50, s * 0.62)
      ..lineTo(s * 0.26, s * 0.74)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
    return _toPng(recorder, size);
  }

  static _Glyph _glyphFor(String name) {
    switch (name) {
      case food:
        return _food;
      case shop:
        return _shop;
      case fuel:
        return _fuel;
      case parking:
        return _parking;
      case transit:
        return _transit;
      case hospital:
        return _hospital;
      default:
        return _dot;
    }
  }

  static Future<Uint8List> _draw(
    double size,
    Color accent,
    _Glyph glyph,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final s = size;
    final center = Offset(s / 2, s / 2);
    final ink = Color.fromRGBO(
      ((accent.r * 255) * 0.70).round(),
      ((accent.g * 255) * 0.70).round(),
      ((accent.b * 255) * 0.70).round(),
      1,
    );

    canvas.drawCircle(
      center.translate(0, s * 0.035),
      s * 0.46,
      Paint()..color = const Color(0x3D000000),
    );
    canvas.drawCircle(
      center,
      s * 0.46,
      Paint()..color = const Color(0xFFF8F9FB),
    );
    canvas.drawCircle(
      center,
      s * 0.46,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x1F000000)
        ..strokeWidth = s * 0.02,
    );

    glyph(canvas, s, ink);
    return _toPng(recorder, size);
  }

  static Future<Uint8List> _toPng(
    ui.PictureRecorder recorder,
    double size,
  ) async {
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.round(), size.round());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  // --- Glifos ---------------------------------------------------------------

  static void _food(Canvas canvas, double s, Color ink) {
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.080
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final x in [0.34, 0.40, 0.46]) {
      canvas.drawLine(Offset(s * x, s * 0.30), Offset(s * x, s * 0.42), paint);
    }
    canvas.drawLine(
      Offset(s * 0.40, s * 0.42),
      Offset(s * 0.40, s * 0.72),
      paint,
    );
    canvas.drawCircle(
      Offset(s * 0.63, s * 0.36),
      s * 0.075,
      Paint()..color = ink,
    );
    canvas.drawLine(
      Offset(s * 0.63, s * 0.44),
      Offset(s * 0.63, s * 0.72),
      paint,
    );
  }

  static void _shop(Canvas canvas, double s, Color ink) {
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.080
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.320,
        s * 0.458,
        s * 0.680,
        s * 0.740,
        Radius.circular(s * 0.052),
      ),
      paint,
    );
    canvas.drawArc(
      Rect.fromLTRB(s * 0.383, s * 0.264, s * 0.617, s * 0.497),
      3.14159,
      3.14159,
      false,
      paint,
    );
  }

  static void _fuel(Canvas canvas, double s, Color ink) {
    final path = Path()
      ..moveTo(s * 0.500, s * 0.260)
      ..cubicTo(
        s * 0.500,
        s * 0.260,
        s * 0.698,
        s * 0.490,
        s * 0.698,
        s * 0.594,
      )
      ..arcTo(
        Rect.fromLTRB(s * 0.302, s * 0.422, s * 0.698, s * 0.766),
        0,
        3.14159,
        false,
      )
      ..cubicTo(
        s * 0.302,
        s * 0.490,
        s * 0.500,
        s * 0.260,
        s * 0.500,
        s * 0.260,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = ink);
  }

  static void _parking(Canvas canvas, double s, Color ink) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'P',
        style: TextStyle(
          color: ink,
          fontSize: s * 0.50,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(s / 2 - painter.width / 2, s / 2 - painter.height / 2),
    );
  }

  static void _transit(Canvas canvas, double s, Color ink) {
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.080
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.26,
        s * 0.28,
        s * 0.74,
        s * 0.62,
        Radius.circular(s * 0.10),
      ),
      paint,
    );
    canvas.drawLine(
      Offset(s * 0.34, s * 0.44),
      Offset(s * 0.66, s * 0.44),
      paint,
    );
    canvas.drawCircle(
      Offset(s * 0.38, s * 0.70),
      s * 0.055,
      Paint()..color = ink,
    );
    canvas.drawCircle(
      Offset(s * 0.62, s * 0.70),
      s * 0.055,
      Paint()..color = ink,
    );
  }

  static void _hospital(Canvas canvas, double s, Color ink) {
    final paint = Paint()..color = ink;
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.43,
        s * 0.28,
        s * 0.57,
        s * 0.72,
        Radius.circular(s * 0.03),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.28,
        s * 0.43,
        s * 0.72,
        s * 0.57,
        Radius.circular(s * 0.03),
      ),
      paint,
    );
  }

  static void _dot(Canvas canvas, double s, Color ink) {
    canvas.drawCircle(Offset(s / 2, s / 2), s * 0.13, Paint()..color = ink);
  }
}

typedef _Glyph = void Function(Canvas canvas, double size, Color ink);
