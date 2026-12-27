import 'dart:async';

import 'package:appmetrica_plugin/appmetrica_plugin.dart';
import 'package:flutter/foundation.dart';

/// Product analytics. Keep event names and attributes aggregate and non-personal:
/// never send search text, profile fields, form answers, post IDs, or titles.
class AppAnalytics {
  AppAnalytics._();

  // AppMetrica's SDK API key is a public client identifier and is included in
  // distributed binaries by design. The separate Post API key is server-only.
  static const _apiKey = String.fromEnvironment(
    'APPMETRICA_API_KEY',
    defaultValue: '114d27d4-24f0-4e0c-a8cd-f1514297fb71',
  );

  static bool _ready = false;

  static Future<void> initialize() async {
    if (_apiKey.isEmpty ||
        kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }

    try {
      await AppMetrica.activate(
        AppMetricaConfig(
          _apiKey,
          appOpenTrackingEnabled: true,
          sessionsAutoTrackingEnabled: true,
          dataSendingEnabled: true,
          advIdentifiersTracking: false,
          locationTracking: false,
          crashReporting: false,
          flutterCrashReporting: false,
          nativeCrashReporting: false,
          anrMonitoring: false,
          revenueAutoTrackingEnabled: false,
        ),
      );
      _ready = true;
    } catch (_) {
      // Analytics must not delay or prevent the app from opening.
    }
  }

  static void event(String name, [Map<String, Object>? attributes]) {
    if (!_ready) return;
    unawaited(_report(name, attributes));
  }

  static Future<void> _report(
    String name,
    Map<String, Object>? attributes,
  ) async {
    try {
      await AppMetrica.reportEventWithMap(name, attributes);
    } catch (_) {
      // Analytics failures are non-fatal and stay out of the user's flow.
    }
  }
}
