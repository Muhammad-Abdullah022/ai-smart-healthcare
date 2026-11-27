import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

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
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: math.min(widget.index ?? _autoIndex(), 12) * widget.step);
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(offset: Offset(0, (1 - _t.value) * widget.offset), child: child),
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

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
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
    return AnimatedBuilder(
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
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -widget.distance * Curves.easeInOut.transform(_c.value)),
          child: child,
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
