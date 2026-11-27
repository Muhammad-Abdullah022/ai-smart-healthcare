import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Small motion toolkit that makes the app feel alive:
///  * [FadeSlideIn]  – items glide in one after another when a screen opens
///  * [Pressable]    – cards gently shrink when pressed
///  * [AnimatedCount] / [AnimatedRing] – numbers and progress rings count up
///  * [LivingGradient] – headers whose colours slowly drift
///  * [FloatingIcon] – an icon that softly bobs
///  * [SmoothPageTransitions] – fade + slide between screens (set in the theme)

/// Slides up and fades in after [index] × [step]. Plays once per widget.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index, this.step = 60, this.offset = 24});

  final Widget child;

  /// Position in the list. Leave empty: items built in the same frame get 0, 1, 2… automatically.
  final int? index;
  final int step; // ms between items
  final double offset; // px it slides from

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  static int _frameCount = 0;
  static bool _resetPending = false;

  static int _autoIndex() {
    if (!_resetPending) {
      _resetPending = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _frameCount = 0;
        _resetPending = false;
      });
    }
    return _frameCount++;
  }

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    // Short, capped delays so a long list never feels slow; the animation runs on the GPU layer only.
    final delay = Duration(milliseconds: math.min(widget.index ?? _autoIndex(), 8) * widget.step);
    if (delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Phone setting "Remove animations": show straight away.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _t,
      child: AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (context, child) => _t.value == 1
            ? child!
            : Transform.translate(offset: Offset(0, (1 - _t.value) * widget.offset), child: child),
      ),
    );
  }
}

/// Shrinks a little while pressed and springs back — a tactile feel for cards and tiles.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.96});

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  Offset? _start;
  DateTime? _at;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        _start = e.position;
        _at = DateTime.now();
        _set(true);
      },
      onPointerMove: (e) {
        if (_start != null && (e.position - _start!).distance > 12) _set(false); // scrolling, not a tap
      },
      onPointerUp: (e) {
        final tap = _down && _at != null && DateTime.now().difference(_at!) < const Duration(milliseconds: 450);
        _set(false);
        if (tap) HapticFeedback.selectionClick(); // a light tick on a real tap
      },
      onPointerCancel: (_) => _set(false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Counts up from 0 to [value] when first shown (and animates on change).
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({super.key, required this.value, this.style, this.suffix = '', this.duration = 900});

  final num value;
  final TextStyle? style;
  final String suffix;
  final int duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: Duration(milliseconds: duration),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('${v.round()}$suffix', style: style),
    );
  }
}

/// A progress ring that fills up smoothly.
class AnimatedRing extends StatelessWidget {
  const AnimatedRing({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    this.size = 78,
    this.stroke = 8,
    this.child,
  });

  final double value; // 0..1
  final Color color;
  final Color track;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: v,
              strokeWidth: stroke,
              strokeCap: StrokeCap.round,
              backgroundColor: track,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          if (child != null) child!,
        ]),
      ),
    );
  }
}

/// A gradient whose colours slowly drift — headers feel alive without being distracting.
class LivingGradient extends StatefulWidget {
  const LivingGradient({super.key, required this.colors, required this.child, this.borderRadius, this.padding});

  final List<Color> colors;
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  State<LivingGradient> createState() => _LivingGradientState();
}

class _LivingGradientState extends State<LivingGradient> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return ClipRRect(
          borderRadius: widget.borderRadius ?? BorderRadius.zero,
          child: Container(
          padding: widget.padding,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            gradient: LinearGradient(
              begin: Alignment(-1 + t * 0.8, -1),
              end: Alignment(1, 1 - t * 0.8),
              colors: widget.colors,
            ),
          ),
          child: Stack(children: [
            // Two soft light circles that float across the header.
            Positioned(
              right: -40 + 30 * t,
              top: -30 + 20 * t,
              child: _Glow(size: 160, opacity: 0.10),
            ),
            Positioned(
              left: -50 + 40 * (1 - t),
              bottom: -60 + 20 * t,
              child: _Glow(size: 140, opacity: 0.07),
            ),
            child!,
          ]),
        ),
        );
      },
    ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.opacity});
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [Colors.white.withValues(alpha: opacity), Colors.white.withValues(alpha: 0)]),
          ),
        ),
      );
}

/// An icon that softly floats up and down.
class FloatingIcon extends StatefulWidget {
  const FloatingIcon({super.key, required this.child, this.distance = 4, this.seconds = 3});
  final Widget child;
  final double distance;
  final int seconds;

  @override
  State<FloatingIcon> createState() => _FloatingIconState();
}

class _FloatingIconState extends State<FloatingIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(seconds: widget.seconds))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -widget.distance * Curves.easeInOut.transform(_c.value)),
            child: child,
          ),
        ),
      );
}

/// Fade + slight slide between screens.
class SmoothPageTransitions extends PageTransitionsBuilder {
  const SmoothPageTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final inT = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final outT = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: inT,
      child: SlideTransition(
        position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(inT),
        child: SlideTransition(
          position: Tween(begin: Offset.zero, end: const Offset(-0.04, 0)).animate(outT),
          child: child,
        ),
      ),
    );
  }
}

/// Gives every child of a list a staggered entrance.
List<Widget> staggered(List<Widget> children, {int step = 55}) =>
    [for (var i = 0; i < children.length; i++) FadeSlideIn(index: i, step: step, child: children[i])];

/// A soft ring that keeps pulsing out of [child] — draws the eye to SOS / live things.
class PulseRing extends StatefulWidget {
  const PulseRing({super.key, required this.child, required this.color, this.size = 44});
  final Widget child;
  final Color color;
  final double size;

  @override
  State<PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<PulseRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        // (kept on its own layer so the pulse never repaints the card)
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Transform.scale(
            scale: 1 + _c.value * 0.6,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.35 * (1 - _c.value)),
              ),
            ),
          ),
        ),
        widget.child,
      ]),
    );
  }
}

// ============================================================ more motion

/// Grey placeholder cards with a light sweeping shine while data loads (like Facebook / YouTube).
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.items = 5});
  final int items;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1F2A24) : const Color(0xFFE9EFEB);
    final shine = dark ? const Color(0xFF2B3831) : const Color(0xFFF7FAF8);
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        );
    final card = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Container(
            width: 46, height: 46, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14))),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            bar(double.infinity, 14),
            const SizedBox(height: 10),
            bar(140, 11),
          ]),
        ),
      ]),
    );
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.5 + 3 * _c.value, -0.3),
            end: Alignment(-0.5 + 3 * _c.value, 0.3),
            colors: [base, shine, base],
          ).createShader(rect),
          child: child,
        ),
        child: ClipRect(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < widget.items; i++) card]),
          ),
        ),
      ),
    );
  }
}

/// Three dots bouncing one after another — "someone is typing".
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, this.color, this.size = 8});
  final Color? color;
  final double size;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.secondary;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Builder(builder: (context) {
              final t = ((_c.value - i * 0.18) % 1.0);
              final up = t < 0.5 ? math.sin(t * 2 * math.pi) : 0.0;
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.size * 0.3),
                child: Transform.translate(
                  offset: Offset(0, -up.clamp(0, 1) * widget.size * 0.9),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.45 + 0.55 * up.clamp(0, 1)), shape: BoxShape.circle),
                  ),
                ),
              );
            }),
        ]),
      ),
    );
  }
}

/// A heartbeat: the child gently grows twice and rests (lub-dub).
class Heartbeat extends StatefulWidget {
  const Heartbeat({super.key, required this.child, this.amount = 0.08});
  final Widget child;
  final double amount;

  @override
  State<Heartbeat> createState() => _HeartbeatState();
}

class _HeartbeatState extends State<Heartbeat> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  double _beat(double t) {
    // two quick bumps then rest
    double bump(double x, double at) => math.max(0, 1 - ((x - at) / 0.08).abs());
    return bump(t, 0.10) + 0.7 * bump(t, 0.28);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) => Transform.scale(scale: 1 + widget.amount * _beat(_c.value), child: child),
        ),
      );
}

/// Text that types itself in, letter by letter (once).
class TypewriterText extends StatelessWidget {
  const TypewriterText(this.text, {super.key, this.style, this.msPerChar = 35});
  final String text;
  final TextStyle? style;
  final int msPerChar;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      key: ValueKey(text),
      tween: IntTween(begin: 0, end: text.length),
      duration: Duration(milliseconds: math.min(text.length * msPerChar, 1200)),
      builder: (context, n, _) => Text(text.substring(0, n), style: style),
    );
  }
}

/// Sound-wave bars that move while the microphone listens.
class WaveBars extends StatefulWidget {
  const WaveBars({super.key, required this.color, this.bars = 5, this.height = 28});
  final Color color;
  final int bars;
  final double height;

  @override
  State<WaveBars> createState() => _WaveBarsState();
}

class _WaveBarsState extends State<WaveBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < widget.bars; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  width: 4,
                  height: widget.height *
                      (0.3 + 0.7 * (0.5 + 0.5 * math.sin(2 * math.pi * (_c.value + i / widget.bars)))),
                  decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(3)),
                ),
            ]),
          ),
        ),
      );
}

/// Shakes left-right once when it first appears (wrong password, missing field…) with a buzz.
class ShakeIn extends StatefulWidget {
  const ShakeIn({super.key, required this.child});
  final Widget child;

  @override
  State<ShakeIn> createState() => _ShakeInState();
}

class _ShakeInState extends State<ShakeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480))..forward();

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(math.sin(_c.value * math.pi * 6) * 10 * (1 - _c.value), 0),
          child: child,
        ),
      );
}

/// A check mark that draws itself inside a circle (success).
class AnimatedCheck extends StatelessWidget {
  const AnimatedCheck({super.key, this.size = 24, this.color = Colors.white, this.background});
  final double size;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutBack,
      builder: (context, t, _) => Transform.scale(
        scale: 0.6 + 0.4 * t.clamp(0, 1.2),
        child: CustomPaint(
          size: Size.square(size),
          painter: _CheckPainter(progress: t.clamp(0, 1), color: color, background: background),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color, this.background});
  final double progress;
  final Color color;
  final Color? background;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    if (background != null) canvas.drawCircle(Offset(r, r), r, Paint()..color = background!);
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.53)
      ..lineTo(size.width * 0.44, size.height * 0.70)
      ..lineTo(size.width * 0.75, size.height * 0.34);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}

/// Plays once when it appears: grows from small with a little overshoot.
class BounceIn extends StatelessWidget {
  const BounceIn({super.key, required this.child, this.ms = 450});
  final Widget child;
  final int ms;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: Duration(milliseconds: ms),
        curve: Curves.elasticOut,
        builder: (context, s, child) => Transform.scale(scale: s, child: child),
        child: child,
      );
}

/// Shakes like a ringing bell every time [signal] changes.
class RingOnChange extends StatefulWidget {
  const RingOnChange({super.key, required this.signal, required this.child});
  final Object? signal;
  final Widget child;

  @override
  State<RingOnChange> createState() => _RingOnChangeState();
}

class _RingOnChangeState extends State<RingOnChange> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didUpdateWidget(RingOnChange old) {
    super.didUpdateWidget(old);
    if (old.signal != widget.signal) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Transform.rotate(
          angle: math.sin(_c.value * math.pi * 8) * 0.35 * (1 - _c.value),
          alignment: Alignment.topCenter,
          child: child,
        ),
      );
}

/// A drop of blood that keeps falling from the icon.
class DrippingDrop extends StatefulWidget {
  const DrippingDrop({super.key, required this.child, this.color = const Color(0xFFC62828)});
  final Widget child;
  final Color color;

  @override
  State<DrippingDrop> createState() => _DrippingDropState();
}

class _DrippingDropState extends State<DrippingDrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          widget.child,
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = Curves.easeIn.transform(_c.value);
              return Positioned(
                bottom: -4 - 18 * t,
                child: Opacity(
                  opacity: (1 - t).clamp(0, 1),
                  child: Icon(Icons.water_drop, size: 10 - 3 * t, color: widget.color),
                ),
              );
            },
          ),
        ]),
      );
}

/// A short burst of confetti + a big tick over the screen (dose taken, booking done…).
void celebrate(BuildContext context, {String? message}) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  HapticFeedback.mediumImpact();
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Celebration(message: message, onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _Celebration extends StatefulWidget {
  const _Celebration({required this.onDone, this.message});
  final VoidCallback onDone;
  final String? message;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: Duration(milliseconds: widget.message == null ? 1100 : 1800))
    ..forward().whenComplete(widget.onDone);
  final _rnd = math.Random();
  late final List<(double, double, double, Color)> _bits = [
    for (var i = 0; i < 28; i++)
      (
        _rnd.nextDouble() * 2 * math.pi, // direction
        140 + _rnd.nextDouble() * 160, // distance
        _rnd.nextDouble() * 6 + 4, // size
        const [Color(0xFF52B788), Color(0xFFFFC857), Color(0xFF7AA7FF), Color(0xFFF2665A), Color(0xFFB7E4C7)][i % 5],
      ),
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_c.value);
          final fade = (1 - _c.value * 1.2 + 0.2).clamp(0.0, 1.0);
          return Center(
            child: Opacity(
              opacity: fade,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                for (final (dir, dist, size, color) in _bits)
                  Transform.translate(
                    offset: Offset(math.cos(dir) * dist * t, math.sin(dir) * dist * t + 80 * t * t),
                    child: Transform.rotate(
                      angle: dir * 4 * t,
                      child: Container(
                          width: size,
                          height: size * 0.6,
                          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
                    ),
                  ),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  const AnimatedCheck(size: 84, background: Color(0xFF2D9D6A)),
                  if (widget.message != null) ...[
                    const SizedBox(height: 12),
                    Material(
                      color: Colors.transparent,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                            color: const Color(0xEE1B4332), borderRadius: BorderRadius.circular(20)),
                        child: Text(widget.message!,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                    ),
                  ],
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}
