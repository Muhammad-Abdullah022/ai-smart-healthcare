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

  late final AnimationController _c;
  late final Animation<double> _t;

  @override
  void initState() {
    super.initState();
    // Short, capped delays so a long list never feels slow; the animation runs on the GPU layer only.
    // The delay is part of the animation itself (no timer), so tests and fast screen changes stay clean.
    final delay = math.min(widget.index ?? _autoIndex(), 8) * widget.step;
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: 420 + delay));
    _t = CurvedAnimation(parent: _c, curve: Interval(delay / (420 + delay), 1, curve: Curves.easeOutCubic));
    _c.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Phone setting "Remove animations": show straight away.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c.value = 1;
    // Inside a card or list item that is itself still gliding in: move with it, don't animate twice.
    final outer = context.getElementForInheritedWidgetOfExactType<_FadeScope>()?.widget as _FadeScope?;
    if (outer != null && outer.state._c.value < 1) _c.value = 1;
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
        child: _FadeScope(state: this, child: widget.child),
        builder: (context, child) => _t.value == 1
            ? child!
            : Transform.translate(offset: Offset(0, (1 - _t.value) * widget.offset), child: child),
      ),
    );
  }
}

/// Lets a [FadeSlideIn] know that a parent is already animating it in.
class _FadeScope extends InheritedWidget {
  const _FadeScope({required this.state, required super.child});
  final _FadeSlideInState state;

  @override
  bool updateShouldNotify(_FadeScope old) => false;
}

/// Switching bottom tabs: the new tab fades and slides in from the side it was tapped on.
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  double _dir = 1;

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _dir = (widget.index > old.index ? 1.0 : -1.0) * (rtl ? -1 : 1);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.25, end: 1).animate(_t),
      child: AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (context, child) => _t.value == 1
            ? child!
            : Transform.translate(offset: Offset(_dir * 28 * (1 - _t.value), 0), child: child),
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

/// Small icons that slowly circle around a centre picture (onboarding, empty screens).
class Orbit extends StatefulWidget {
  const Orbit({super.key, required this.center, required this.satellites, this.radius = 110, this.seconds = 18});
  final Widget center;
  final List<Widget> satellites;
  final double radius;
  final int seconds;

  @override
  State<Orbit> createState() => _OrbitState();
}

class _OrbitState extends State<Orbit> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(seconds: widget.seconds))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.radius;
    return RepaintBoundary(
      child: SizedBox(
        width: r * 2 + 48,
        height: r * 2 + 48,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Stack(alignment: Alignment.center, children: [
            widget.center,
            for (var i = 0; i < widget.satellites.length; i++)
              Builder(builder: (context) {
                final a = 2 * math.pi * (_c.value + i / widget.satellites.length);
                return Transform.translate(
                  offset: Offset(math.cos(a) * r, math.sin(a) * r * 0.85),
                  child: widget.satellites[i],
                );
              }),
          ]),
        ),
      ),
    );
  }
}

/// A small round badge used as an orbiting satellite.
class OrbitBadge extends StatelessWidget {
  const OrbitBadge(this.icon, {super.key, required this.color, required this.background});
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: background,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Icon(icon, color: color, size: 22),
      );
}

/// Turns over in 3D between [front] and [back] when tapped.
class FlipCard extends StatefulWidget {
  const FlipCard({super.key, required this.front, required this.back});
  final Widget front;
  final Widget back;

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _flip() {
    HapticFeedback.selectionClick();
    _c.isCompleted || _c.velocity > 0 ? _c.reverse() : _c.forward();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _flip,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(_c.value);
          final angle = t * math.pi;
          final showBack = angle > math.pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: showBack
                ? Transform(
                    alignment: Alignment.center, transform: Matrix4.identity()..rotateY(math.pi), child: widget.back)
                : widget.front,
          );
        },
      ),
    );
  }
}

/// A dot that softly "breathes" (online / live).
class BreathingDot extends StatefulWidget {
  const BreathingDot({super.key, required this.color, this.size = 9});
  final Color color;
  final double size;

  @override
  State<BreathingDot> createState() => _BreathingDotState();
}

class _BreathingDotState extends State<BreathingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: widget.color.withValues(alpha: 0.6 * (1 - _c.value)),
                    blurRadius: 2 + 6 * _c.value,
                    spreadRadius: 3 * _c.value),
              ],
            ),
          ),
        ),
      );
}

/// A bright line that sweeps up and down over [child] — "the AI is reading this".
class ScannerSweep extends StatefulWidget {
  const ScannerSweep({super.key, required this.child, this.color = const Color(0xFF52B788)});
  final Widget child;
  final Color color;

  @override
  State<ScannerSweep> createState() => _ScannerSweepState();
}

class _ScannerSweepState extends State<ScannerSweep> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, c) => Stack(children: [
            widget.child,
            AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Positioned(
                left: 0,
                right: 0,
                top: (c.maxHeight.isFinite ? c.maxHeight - 4 : 120) * Curves.easeInOut.transform(_c.value),
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: widget.color,
                    boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.7), blurRadius: 12, spreadRadius: 2)],
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

/// A speedometer-style dial that sweeps up to [value] (0..1).
class ScoreDial extends StatelessWidget {
  const ScoreDial(
      {super.key, required this.value, required this.label, this.size = 170, this.color, this.track, this.labelColor});
  final double value;
  final String label;
  final double size;
  final Color? color;
  final Color? track;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.secondary;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size * 0.62,
        child: CustomPaint(
          painter: _DialPainter(v, c, track ?? Theme.of(context).dividerColor),
          child: Align(
            alignment: const Alignment(0, 0.75),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${(v * 100).round()}',
                  style: TextStyle(fontSize: size * 0.2, fontWeight: FontWeight.w900, color: c, height: 1)),
              Text(label, style: TextStyle(fontSize: size * 0.075, color: labelColor ?? Theme.of(context).hintColor)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.v, this.color, this.track);
  final double v;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: Offset(size.width / 2, size.height * 0.95), radius: size.width / 2 - 10);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, base);
    canvas.drawArc(rect, math.pi, math.pi * v, false, base..color = color);
    // needle
    final a = math.pi + math.pi * v;
    final c = rect.center;
    canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * (rect.width / 2 - 22),
        Paint()
          ..color = color
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(c, 7, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.v != v || old.color != color;
}

/// Heart that pops and fills when switched on.
class HeartToggle extends StatelessWidget {
  const HeartToggle({super.key, required this.on, required this.onChanged, this.size = 24, this.offColor});
  final bool on;
  /// Colour of the empty heart (needed on a white button inside a white-text app bar).
  final Color? offColor;
  final ValueChanged<bool> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: on ? 'Remove from favourites' : 'Add to favourites',
      onPressed: () {
        HapticFeedback.lightImpact();
        onChanged(!on);
      },
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        transitionBuilder: (child, a) => ScaleTransition(
            scale: Tween(begin: 0.3, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.elasticOut)),
            child: child),
        child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(on), size: size, color: on ? const Color(0xFFE11D48) : offColor),
      ),
    );
  }
}

/// Sun that turns into a moon (dark mode).
class SunMoon extends StatelessWidget {
  const SunMoon({super.key, required this.dark, this.size = 22});
  final bool dark;
  final double size;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        transitionBuilder: (child, a) => RotationTransition(
          turns: Tween(begin: 0.5, end: 1.0).animate(a),
          child: ScaleTransition(scale: a, child: child),
        ),
        child: Icon(dark ? Icons.nightlight_round : Icons.wb_sunny_rounded,
            key: ValueKey(dark), size: size, color: dark ? const Color(0xFFB9AEFF) : const Color(0xFFF2B33D)),
      );
}

/// Sun with slowly turning rays by day; moon with twinkling stars at night.
class SkyBadge extends StatefulWidget {
  const SkyBadge({super.key, this.size = 30});
  final double size;

  @override
  State<SkyBadge> createState() => _SkyBadgeState();
}

class _SkyBadgeState extends State<SkyBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final night = h < 6 || h >= 19;
    final s = widget.size;
    return RepaintBoundary(
      child: SizedBox(
        width: s * 1.8,
        height: s * 1.3,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            if (night) ...[
              for (final (dx, dy, phase) in const [(-0.75, -0.45, 0.0), (0.8, -0.2, 0.33), (0.55, 0.55, 0.66)])
                Align(
                  alignment: Alignment(dx, dy),
                  child: Opacity(
                    opacity: 0.25 + 0.75 * (0.5 + 0.5 * math.sin(2 * math.pi * (_c.value * 4 + phase))),
                    child: Icon(Icons.star_rounded, size: s * 0.32, color: const Color(0xFFFFF3C4)),
                  ),
                ),
              Icon(Icons.nightlight_round, size: s, color: const Color(0xFFFFF3C4)),
            ] else
              Transform.rotate(
                angle: 2 * math.pi * _c.value,
                child: Icon(Icons.wb_sunny_rounded, size: s, color: const Color(0xFFFFC857)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// "● 0:07  ||||||" shown while a voice message is being recorded.
class RecordingStrip extends StatefulWidget {
  const RecordingStrip({super.key, this.color = const Color(0xFFDC2626)});
  final Color color;

  @override
  State<RecordingStrip> createState() => _RecordingStripState();
}

class _RecordingStripState extends State<RecordingStrip> {
  final _start = DateTime.now();
  late final _timer = Stream.periodic(const Duration(seconds: 1));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(children: [
        BreathingDot(color: widget.color, size: 10),
        const SizedBox(width: 8),
        StreamBuilder(
          stream: _timer,
          builder: (context, _) {
            final s = DateTime.now().difference(_start).inSeconds;
            return Text('${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                style: TextStyle(color: widget.color, fontWeight: FontWeight.w700, fontFeatures: const []));
          },
        ),
        const SizedBox(width: 12),
        Expanded(child: Align(alignment: Alignment.centerLeft, child: WaveBars(color: widget.color, bars: 14, height: 22))),
      ]),
    );
  }
}

/// Bar under a new password: red → amber → green as it gets stronger.
class PasswordStrength extends StatelessWidget {
  const PasswordStrength({super.key, required this.controller});
  final TextEditingController controller;

  static (double, String, Color) _rate(String p) {
    var score = 0;
    if (p.length >= 8) score++;
    if (p.length >= 12) score++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) score++;
    if (RegExp(r'\d').hasMatch(p)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    if (p.isEmpty) return (0.0, '', const Color(0xFFDC2626));
    if (score <= 2) return (0.33, 'Weak', const Color(0xFFDC2626));
    if (score == 3) return (0.66, 'Okay', const Color(0xFFF59E0B));
    return (1.0, 'Strong', const Color(0xFF16A34A));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, v, _) {
        final (value, label, color) = _rate(v.text);
        if (v.text.isEmpty) return const SizedBox(height: 8);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
          child: Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: value),
                  duration: const Duration(milliseconds: 350),
                  builder: (context, x, _) => TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: color),
                    duration: const Duration(milliseconds: 350),
                    builder: (context, c, _) => LinearProgressIndicator(
                      value: x, minHeight: 6, color: c, backgroundColor: c?.withValues(alpha: 0.15)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(label, key: ValueKey(label), style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ]),
        );
      },
    );
  }
}

/// A sheet of paper with a glowing line scanning it — "the AI is reading your document".
class ScanningPaper extends StatelessWidget {
  const ScanningPaper({super.key, this.size = 90, this.color = const Color(0xFF52B788)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).dividerColor;
    return SizedBox(
      width: size,
      height: size * 1.25,
      child: ScannerSweep(
        color: color,
        child: Container(
          width: size,
          height: size * 1.25,
          padding: EdgeInsets.all(size * 0.14),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: line, width: 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final w in const [0.9, 0.6, 0.8, 0.5, 0.75, 0.65])
              Container(
                margin: EdgeInsets.only(bottom: size * 0.07),
                width: size * 0.72 * w,
                height: size * 0.05,
                decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Full-screen card that flips away after the app language changes ("اردو" / "English").
class LanguageFlash extends StatefulWidget {
  const LanguageFlash({super.key, required this.text, required this.color});
  final String text;
  final Color color;

  @override
  State<LanguageFlash> createState() => _LanguageFlashState();
}

class _LanguageFlashState extends State<LanguageFlash> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            if (_c.isCompleted) return const SizedBox.shrink();
            final t = Curves.easeInCubic.transform(_c.value);
            return Opacity(
              opacity: (1 - t).clamp(0.0, 1.0),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0015)
                  ..rotateY(t * math.pi / 2),
                child: Container(
                  color: widget.color,
                  alignment: Alignment.center,
                  child: Material(
                    color: Colors.transparent,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.translate_rounded, color: Colors.white, size: 40),
                      const SizedBox(width: 14),
                      Text(widget.text,
                          style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      );
}
