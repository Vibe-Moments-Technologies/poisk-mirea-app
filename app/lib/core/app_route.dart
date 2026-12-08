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
  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => super.buildTransitions(
    context,
    animation,
    const AlwaysStoppedAnimation<double>(0),
    child,
  );
}
