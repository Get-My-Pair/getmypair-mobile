import 'package:flutter/material.dart';

import '../../routes.dart';

/// Global navigator for auth redirects outside widget context (e.g. Dio 401).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Navigate to login / onboarding after session clear. Safe to call repeatedly.
void navigateToLoginAfterSessionExpiry() {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;
  nav.pushNamedAndRemoveUntil(AppRoutes.onboarding, (route) => false);
}

/// Callback set by [MyApp] so network layers can notify [AuthBloc].
class SessionExpiryNotifier {
  SessionExpiryNotifier._();

  static void Function()? onSessionExpired;
  static bool _handling = false;

  static void notify() {
    if (_handling) return;
    _handling = true;
    try {
      onSessionExpired?.call();
    } finally {
      // Allow a later expiry after user logs in again.
      Future<void>.delayed(const Duration(seconds: 2), () {
        _handling = false;
      });
    }
  }
}
