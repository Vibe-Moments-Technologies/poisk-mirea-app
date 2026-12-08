import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Platform navigation owns the back gesture and its competition with galleries.
Route<T> appRoute<T>(BuildContext context, Widget page) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return PageRouteBuilder<T>(pageBuilder: (_, _, _) => page,
      transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero);
  }
  return Theme.of(context).platform == TargetPlatform.iOS
      ? CupertinoPageRoute<T>(builder: (_) => page)
      : MaterialPageRoute<T>(builder: (_) => page);
}
