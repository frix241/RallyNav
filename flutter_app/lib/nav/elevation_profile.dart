import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../ui/format.dart';
import 'route.dart';

class ElevationProfile extends StatefulWidget {
  const ElevationProfile({
    super.key,
    required this.route,
    required this.onSelect,
  });

  final RoadRoute route;
  final ValueChanged<LatLng> onSelect;

  static bool hasData(RoadRoute route) => route.elevationMeters != null;

  @override
  State<ElevationProfile> createState() => _ElevationProfileState();
}

class _ElevationProfileState extends State<ElevationProfile> {
  double? _min;
  double? _max;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _updateRange();
  }

  @override
  void didUpdateWidget(ElevationProfile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.route, widget.route)) {
      _selected = null;
      _updateRange();
    }
  }

  void _updateRange() {
    _min = _max = null;
    final elevations = widget.route.elevationMeters;
    if (elevations == null) return;
    for (final altitude in elevations) {
      if (altitude == null) continue;
      if (_min == null || altitude < _min!) _min = altitude;
      if (_max == null || altitude > _max!) _max = altitude;
    }
  }

  void _select(double fraction) {
    final route = widget.route;
    final distances = route.offsets;
    final target = fraction.clamp(0.0, 1.0) * distances.last;
    var low = 0;
    var high = distances.length - 1;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (distances[middle] < target) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low > 0 && target - distances[low - 1] < distances[low] - target) {
      low--;
    }
    setState(() => _selected = low);
    widget.onSelect(route.points[low]);
  }

  @override
  Widget build(BuildContext context) {
    final min = _min;
    final max = _max;
    if (min == null || max == null) return const SizedBox.shrink();
    final route = widget.route;
    final selected = _selected;
    final altitude = selected == null ? null : route.elevationMeters![selected];
    final theme = Theme.of(context);
    final total = route.offsets.last;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${max.round()} m', style: theme.textTheme.labelSmall),
            if (selected != null)
              Text(
                '${distanceLabel(route.offsets[selected])} · '
                '${altitude == null ? '—' : '${altitude.round()} m'}',
                style: theme.textTheme.labelMedium,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            height: 104,
            child: LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (event) =>
                    _select(event.localPosition.dx / constraints.maxWidth),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: _ProfilePainter(
                          route: route,
                          min: min,
                          max: max,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    if (selected != null)
                      Align(
                        alignment: Alignment(
                          total == 0
                              ? -1
                              : 2 * route.offsets[selected] / total - 1,
                          0,
                        ),
                        child: ColoredBox(
                          color: theme.colorScheme.onSurface,
                          child: const SizedBox(width: 1, height: 104),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${min.round()} m', style: theme.textTheme.labelSmall),
            Text(distanceLabel(total), style: theme.textTheme.labelSmall),
          ],
        ),
      ],
    );
  }
}

class _ProfilePainter extends CustomPainter {
  const _ProfilePainter({
    required this.route,
    required this.min,
    required this.max,
    required this.color,
  });

  final RoadRoute route;
  final double min;
  final double max;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 3.0;
    final length = route.offsets.last;
    final elevations = route.elevationMeters!;
    final path = Path();
    final dots = Paint()..color = color;
    for (var i = 0; i < elevations.length; i++) {
      final altitude = elevations[i];
      if (altitude == null) continue;
      final x = length == 0 ? 0.0 : route.offsets[i] / length * size.width;
      final y = max == min
          ? size.height / 2
          : inset + (max - altitude) / (max - min) * (size.height - 2 * inset);
      if (i == 0 || elevations[i - 1] == null) {
        path.moveTo(x, y);
        if (i + 1 == elevations.length || elevations[i + 1] == null) {
          canvas.drawCircle(Offset(x, y), inset, dots);
        }
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_ProfilePainter oldDelegate) =>
      !identical(oldDelegate.route, route) || oldDelegate.color != color;
}
