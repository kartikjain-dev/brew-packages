import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../tokens/brew_layout.dart';

/// A number that springs toward its target and can be sent somewhere else
/// mid-flight without a jump: the new run starts where the old one is, at the
/// speed it had. Use it for things that move and may be interrupted, such as
/// a selection indicator or a collapsing panel.
class BrewSpringValue {
  BrewSpringValue({
    required TickerProvider vsync,
    double initial = 0,
    SpringDescription? spring,
  }) : spring = spring ?? BrewMotion.spring,
       _target = initial,
       _controller = AnimationController.unbounded(
         vsync: vsync,
         value: initial,
       );

  final SpringDescription spring;
  final AnimationController _controller;
  double _target;

  /// Listen to this to rebuild as the value moves.
  Animation<double> get animation => _controller;

  double get value => _controller.value;

  /// Where the value is heading, or resting.
  double get target => _target;

  bool get isAnimating => _controller.isAnimating;

  /// Heads for [target]. With [animate] false (reduced motion, a first
  /// layout) the value is there at once.
  void moveTo(double target, {bool animate = true}) {
    if (!animate) {
      _target = target;
      _controller
        ..stop()
        ..value = target;
      return;
    }
    if (target == _target && (isAnimating || value == target)) return;
    _target = target;
    _controller
        .animateWith(
          SpringSimulation(spring, value, target, _controller.velocity),
        )
        // A spring stops within a tolerance of its target; finish on it. Not
        // reached when another move interrupts this one.
        .whenComplete(() => _controller.value = _target);
  }

  void dispose() => _controller.dispose();
}
