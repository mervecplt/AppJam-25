import 'package:flutter/material.dart';
import '../../features/alert/screens/alert_screen.dart';

class NavigationService {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static Future<void> triggerAlert() async {
    // This function can be called from anywhere, even background callbacks
    // (provided the app isolate is running).

    // Check if we are already on the alert screen to avoid stacking
    // Implementation detail: For now, just push. In prod, check route stack.

    debugPrint("⚠️ TRIGGERING EARTHQUAKE ALERT ⚠️");

    if (navigatorKey.currentState != null) {
      navigatorKey.currentState!.push(
        MaterialPageRoute(builder: (context) => const AlertScreen()),
      );
    } else {
      debugPrint("Navigator state is null, cannot push alert screen.");
    }
  }
}
