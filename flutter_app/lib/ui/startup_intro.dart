import 'package:material_ui/material_ui.dart';

import 'rally_mark.dart';

/// Plays once before mounting the Android platform map view.
class StartupIntro extends StatefulWidget {
  const StartupIntro({super.key, required this.child});

  final Widget child;

  @override
  State<StartupIntro> createState() => _StartupIntroState();
}

class _StartupIntroState extends State<StartupIntro>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..addStatusListener(_onStatus);
  bool _finished = false;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) setState(() => _finished = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_finished) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _finished = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_finished && !_animation.isAnimating) {
          _animation.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_finished) return widget.child;
    return ExcludeSemantics(
      child: AbsorbPointer(
        child: ColoredBox(
          color: theme.colorScheme.surface,
          child: StageBackdrop(
            child: Center(
              child: AnimatedBuilder(
                animation: _animation,
                child: Text(
                  'RallyNav',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                builder: (context, wordmark) {
                  final t = _animation.value;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 120,
                        height: 112,
                        child: FittedBox(
                          child: RallyMark(
                            trace: const Interval(0, .52).transform(t),
                            fill: const Interval(.52, .72).transform(t),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      ClipRect(
                        clipper: _LogoReveal(
                          const Interval(
                            .63,
                            .84,
                            curve: Curves.easeOutCubic,
                          ).transform(t),
                        ),
                        child: wordmark,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LogoReveal extends CustomClipper<Rect> {
  const _LogoReveal(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);

  @override
  bool shouldReclip(_LogoReveal oldClipper) => oldClipper.progress != progress;
}
