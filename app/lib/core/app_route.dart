import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

Route<T> appRoute<T>(BuildContext context, Widget page) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return _AppCupertinoRoute<T>(builder: (_) => page, reduced: reduced);
  }
  if (reduced) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => page,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );
  }
  return MaterialPageRoute<T>(builder: (_) => page);
}

/// Keep the covered screen stationary while Cupertino owns the edge gesture.
class _AppCupertinoRoute<T> extends CupertinoPageRoute<T> {
  _AppCupertinoRoute({required super.builder, required this.reduced});
  final bool reduced;
  @override
  Duration get transitionDuration =>
      reduced ? Duration.zero : super.transitionDuration;
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : super.reverseTransitionDuration;
  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      (_, _, _, _, child) => child;
  bool _dragging = false;
  double _width = 1;
  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    _width = MediaQuery.sizeOf(context).width;
    return CupertinoPageTransition(
      primaryRouteAnimation: animation,
      secondaryRouteAnimation: const AlwaysStoppedAnimation<double>(0),
      linearTransition: popGestureInProgress,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) {
          if (!popGestureEnabled) return;
          _dragging = true;
          navigator!.didStartUserGesture();
        },
        onHorizontalDragUpdate: (details) {
          if (_dragging) controller!.value -= details.delta.dx / _width;
        },
        onHorizontalDragEnd: (details) =>
            _finish(details.velocity.pixelsPerSecond.dx),
        onHorizontalDragCancel: () => _finish(0),
        child: child,
      ),
    );
  }

  Future<void> _finish(double velocity) async {
    if (!_dragging) return;
    _dragging = false;
    final nav = navigator!;
    final pop = velocity > 700 || (velocity >= -700 && controller!.value < .5);
    try {
      if (pop) {
        nav.pop();
        await controller!
            .animateBack(0, duration: const Duration(milliseconds: 220))
            .orCancel;
      } else {
        await controller!
            .animateTo(1, duration: const Duration(milliseconds: 220))
            .orCancel;
      }
    } catch (_) {
      // A replacement route may dispose its animation during the gesture.
    } finally {
      if (nav.mounted) nav.didStopUserGesture();
    }
  }
}
