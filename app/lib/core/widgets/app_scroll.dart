import 'package:flutter/material.dart';

/// The platform supplies iOS bounce and Android clamping.
class AppScroll {
  const AppScroll._();
  static const ScrollPhysics plain = ScrollPhysics();
  static const ScrollPhysics refreshable = AlwaysScrollableScrollPhysics();
}
