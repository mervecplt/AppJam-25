import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../../features/alert/screens/alert_screen.dart';

class NavigationService {
  static final GlobalKey<NavigatorState> navigatorKey =
  GlobalKey<NavigatorState>();

  // Prevent multiple alert screens from stacking
  static bool _isAlertScreenOpen = false;

  // Track if there's an active alert that should keep showing
  static bool _isAlertActive = false;

  // Timer to periodically check if alert should be shown
  static Timer? _alertFocusTimer;

  static bool get isAlertScreenOpen => _isAlertScreenOpen;
  static bool get isAlertActive => _isAlertActive;

  /// Start persistent alert - will keep reopening until dismissed
  static Future<void> triggerAlert() async {
    if (_isAlertActive && _isAlertScreenOpen) {
      return;
    }

    _isAlertActive = true;

    // Bring app to foreground
    FlutterForegroundTask.launchApp();

    // Start the focus timer to keep alert on screen
    _startAlertFocusTimer();

    // Show the alert
    await _showAlertScreen();
  }

  static Future<void> _showAlertScreen() async {
    if (_isAlertScreenOpen) {
      return;
    }

    if (navigatorKey.currentState != null) {
      _isAlertScreenOpen = true;

      await navigatorKey.currentState!.push(
        MaterialPageRoute(builder: (context) => const AlertScreen()),
      );

      // If we get here, the screen was popped
      _isAlertScreenOpen = false;
      _isAlertScreenOpen = false;

      // If alert is still active, we need to reopen it
      if (_isAlertActive) {
        _showAlertScreen();
      }
    } else {
    }
  }

  /// Start a timer that periodically checks if alert should be shown
  static void _startAlertFocusTimer() {
    _alertFocusTimer?.cancel();
    _alertFocusTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_isAlertActive && !_isAlertScreenOpen) {
        FlutterForegroundTask.launchApp();
        _showAlertScreen();
      }
    });
  }

  /// User explicitly closed the alert (GÜVENDEYİM button)
  static void closeAlert() {
    _isAlertActive = false;
    _isAlertScreenOpen = false;
    _alertFocusTimer?.cancel();
    _alertFocusTimer = null;
  }
}
