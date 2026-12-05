import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../l10n/gpx_note_strings.dart';
import '../ui/format.dart';
import 'route.dart';
import 'route_library.dart';

class PaceSign extends StatelessWidget {
  const PaceSign({super.key, required this.step});
  final RouteStep step;
  static final _direction = RegExp(r'izquierda|derecha');
  static final _phraseEnd = RegExp(r'[,.(]');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final instruction = step.instruction;
    final end = instruction.indexOf(_phraseEnd);
    final text = (end < 0 ? instruction : instruction.substring(0, end))
        .toLowerCase();
    final direction = _direction.stringMatch(text);
    final severity = step.severity;
    final shape = switch (text) {
      _ when text == 'llegar al destino' => _SignShape.finish,
      _ when text.contains('rotonda') => _SignShape.circle,
      _
          when text == 'u' ||
              text.contains('dar la vuelta') ||
              text.contains('horquilla') ||
              severity == 1 =>
        _SignShape.hairpin,
      _ when direction == null => _SignShape.straight,
      _ when text.startsWith('cuadr') => _SignShape.corner,
      _ when text.contains('cerrado') || severity == 2 => _SignShape.sharp,
      _ when text.contains('mantente') || (severity != null && severity >= 5) =>
        _SignShape.sweep,
      _ => _SignShape.corner,
    };
    final (surface, ink) = switch (severity ?? 6) {
      <= 2 => (const Color(0xFF3C201E), const Color(0xFFFF9C89)),
      <= 4 => (const Color(0xFF412C14), const Color(0xFFFFC276)),
      _ => (const Color(0xFF16332E), const Color(0xFFA4F2D3)),
    };
    return Semantics(
      label: severity == null ? null : l10n.curveSeverity(severity),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ink.withValues(alpha: .42)),
        ),
        child: SizedBox(
          width: 56,
          height: 56,
          child: Stack(
            children: [
              Positioned.fill(
                child: step.isUserNote
                    ? Icon(Icons.sticky_note_2_outlined, color: ink, size: 30)
                    : CustomPaint(
                        painter: _SignPainter(ink, shape == _SignShape.circle),
                        child: shape == _SignShape.circle
                            ? null
                            : Center(
                                child: Transform.flip(
                                  flipX:
                                      direction == 'izquierda' ||
                                      (direction == null &&
                                          shape == _SignShape.hairpin),
                                  child: SvgPicture.asset(
                                    'assets/maneuvers/${shape.asset}.svg',
                                    width: 46,
                                    height: 46,
                                    colorFilter: ColorFilter.mode(
                                      ink,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ),
                              ),
                      ),
              ),
              if (severity != null)
                Positioned(
                  bottom: 3,
                  right: 5,
                  child: Text(
                    '$severity',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: ink,
                      fontSize: 17,
                      height: 1,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _SignShape {
  straight('straight'),
  sweep('turn_slight_right'),
  corner('turn_right'),
  sharp('turn_sharp_right'),
  hairpin('u_turn_right'),
  circle(null),
  finish('flag_check');

  const _SignShape(this.asset);
  final String? asset;
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.color, this.roundabout);
  final Color color;
  final bool roundabout;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 56, size.height / 56);
    final ink = Paint()..color = color;
    final hatch = Paint()
      ..color = color.withValues(alpha: .12)
      ..strokeWidth = 1.4;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1, 1, 54, 54),
        const Radius.circular(7),
      ),
    );
    for (var start = -12.0; start < 43; start += 5) {
      canvas.drawLine(Offset(start, 55), Offset(start + 18, 35), hatch);
    }
    canvas.restore();
    if (!roundabout) return;
    // No exit is supplied by the route, so show circulation without an exit.
    final path = Path()
      ..addArc(const Rect.fromLTWH(14, 9, 30, 30), math.pi / 2, -math.pi * 1.5);
    canvas.drawPath(
      path,
      ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      Path()
        ..moveTo(14, 36)
        ..lineTo(6, 23)
        ..lineTo(22, 23)
        ..close(),
      ink..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_SignPainter oldDelegate) =>
      roundabout != oldDelegate.roundabout || color != oldDelegate.color;
}

class Roadbook extends StatefulWidget {
  const Roadbook({
    super.key,
    required this.route,
    required this.fromGpx,
    this.onNotesChanged,
  });

  final RoadRoute route;
  final bool fromGpx;
  final Future<RoadRoute?> Function(List<RouteStep>)? onNotesChanged;

  @override
  State<Roadbook> createState() => _RoadbookState();
}

class _RoadbookState extends State<Roadbook> {
  late RoadRoute _route = widget.route;
  bool _saving = false;

  double? _distance(String? value) =>
      double.tryParse((value ?? '').trim().replaceAll(',', '.'));

  int? _lead(String? value) => int.tryParse((value ?? '').trim(), radix: 10);

  Future<void> _editNote([RouteStep? step]) async {
    final l10n = AppLocalizations.of(context)!;
    final formKey = GlobalKey<FormState>();
    late String text;
    late double distance;
    late int lead;
    final result = await showDialog<({RouteStep? note})>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(step == null ? l10n.addGpxNote : l10n.editGpxNote),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: step?.instruction,
                decoration: InputDecoration(labelText: l10n.gpxNoteText),
                maxLength: 180,
                maxLines: 2,
                textInputAction: TextInputAction.next,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? l10n.gpxNoteTextRequired
                    : null,
                onSaved: (value) => text = value!.trim(),
              ),
              TextFormField(
                initialValue: step?.atMeters.toString() ?? '0',
                decoration: InputDecoration(
                  labelText: l10n.gpxNoteDistance,
                  helperText: l10n.gpxNoteRouteLength(
                    distanceLabel(_route.distanceMeters),
                  ),
                  suffixText: 'm',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  final meters = _distance(value);
                  return meters == null ||
                          !meters.isFinite ||
                          meters < 0 ||
                          meters > _route.distanceMeters
                      ? l10n.gpxNoteDistanceInvalid
                      : null;
                },
                onSaved: (value) => distance = _distance(value)!,
              ),
              TextFormField(
                initialValue: step?.leadMeters?.toString() ?? '100',
                decoration: InputDecoration(
                  labelText: l10n.gpxNoteLead,
                  suffixText: 'm',
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  final meters = _lead(value);
                  return meters == null || meters < 0
                      ? l10n.gpxNoteLeadInvalid
                      : null;
                },
                onSaved: (value) => lead = _lead(value)!,
              ),
            ],
          ),
        ),
        actions: [
          if (step != null)
            TextButton(
              onPressed: () => Navigator.pop(context, (note: null)),
              child: Text(l10n.removeGpxNote),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final form = formKey.currentState!;
              if (!form.validate()) return;
              form.save();
              Navigator.pop(context, (
                note: RouteStep(distance, text, '', leadMeters: lead),
              ));
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;

    final steps = [..._route.steps];
    if (step != null) steps.remove(step);
    final note = result.note;
    if (note != null) {
      final position = steps.indexWhere(
        (other) => other.atMeters >= note.atMeters,
      );
      steps.insert(position < 0 ? steps.length : position, note);
    }

    setState(() => _saving = true);
    RoadRoute? updated;
    try {
      updated = await widget.onNotesChanged!(steps);
    } on Exception {
      // A failed save leaves the current roadbook and route unchanged.
    } finally {
      if (mounted) {
        setState(() {
          if (updated != null) _route = updated;
          _saving = false;
        });
      }
    }
    if (mounted && updated == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.routeSaveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final canEdit = widget.fromGpx && widget.onNotesChanged != null;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.roadbook),
          actions: [
            if (canEdit)
              IconButton(
                tooltip: l10n.addGpxNote,
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: _saving ? null : _editNote,
              ),
            IconButton(
              tooltip: l10n.saveRoute,
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: _saving
                  ? null
                  : () => addToRouteLibrary(context, _route, widget.fromGpx),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: _route.steps.length,
            separatorBuilder: (_, _) => const Divider(height: 20),
            itemBuilder: (context, index) {
              final step = _route.steps[index];
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PaceSign(step: step),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          distanceLabel(step.atMeters),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        Text(
                          step.instruction,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (step.street.isNotEmpty) Text(step.street),
                        if (step.leadMeters case final lead?)
                          Text(l10n.gpxNoteLeadLabel(lead)),
                      ],
                    ),
                  ),
                  if (canEdit && step.isUserNote)
                    IconButton(
                      tooltip: l10n.editGpxNote,
                      onPressed: _saving ? null : () => _editNote(step),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
