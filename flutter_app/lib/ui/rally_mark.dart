import 'package:material_ui/material_ui.dart';

/// The same RallyNav mark used by the Android launcher.
class RallyMark extends StatelessWidget {
  const RallyMark({super.key, this.trace = 1, this.fill = 1});

  final double trace;
  final double fill;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: fill),
          borderRadius: BorderRadius.circular(8),
        ),
        child: SizedBox(
          width: 30,
          height: 28,
          child: CustomPaint(
            painter: _MarkPainter(
              Color.lerp(scheme.primary, scheme.onPrimary, fill)!,
              trace,
              fill,
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.ink, this.trace, this.fill);
  final Color ink;
  final double trace;
  final double fill;

  static final _mark = Path()
    ..moveTo(18, 50)
    ..lineTo(34, 20)
    ..quadraticBezierTo(39, 11, 49, 11)
    ..lineTo(56, 11)
    ..lineTo(50, 21)
    ..lineTo(47, 21)
    ..quadraticBezierTo(43, 21, 41, 25)
    ..lineTo(33, 40)
    ..lineTo(46, 40)
    ..lineTo(55, 25)
    ..lineTo(62, 25)
    ..quadraticBezierTo(68, 25, 71, 31)
    ..lineTo(81, 50)
    ..lineTo(68, 50)
    ..lineTo(61, 37)
    ..lineTo(53, 50)
    ..close();
  static final _outline = _mark.computeMetrics().single;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(.33);
    canvas.translate(-49, -31);
    if (fill > 0) {
      canvas.drawPath(_mark, Paint()..color = ink.withValues(alpha: fill));
    }
    if (trace > 0 && fill < 1) {
      canvas.drawPath(
        _outline.extractPath(0, _outline.length * trace),
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      ink != oldDelegate.ink ||
      trace != oldDelegate.trace ||
      fill != oldDelegate.fill;
}

/// Rally-stage switchbacks used as a quiet backdrop for the car render.
class StageBackdrop extends StatelessWidget {
  const StageBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: SizedBox(
      width: double.infinity,
      child: CustomPaint(
        painter: _StagePainter(Theme.of(context).colorScheme.primary),
        child: child,
      ),
    ),
  );
}

class _StagePainter extends CustomPainter {
  const _StagePainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = ink.withValues(alpha: .13)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final x = size.width;
    final y = size.height;
    for (final offset in [0.0, 10.0, 20.0]) {
      final path = Path()
        ..moveTo(-20, y * .86 + offset)
        ..cubicTo(
          x * .19,
          y * .92 + offset,
          x * .39,
          y * .65 + offset,
          x * .19,
          y * .43 + offset,
        )
        ..cubicTo(
          x * .01,
          y * .23 + offset,
          x * .45,
          y * .11 + offset,
          x * .64,
          y * .28 + offset,
        )
        ..cubicTo(
          x * .83,
          y * .46 + offset,
          x * .76,
          y * .22 + offset,
          x + 14,
          offset,
        );
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(_StagePainter oldDelegate) => ink != oldDelegate.ink;
}
