import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/navigation_service.dart';
import 'core/services/native_mesh_service.dart';
import 'core/services/notification_service.dart';
import 'features/onboarding/screens/welcome_screen.dart';
import 'features/dashboard/screens/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  try {
    await Firebase.initializeApp();
    debugPrint('🔥 Firebase initialized successfully');
  } catch (e) {
    debugPrint('⚠️ Firebase initialization failed: $e');
    debugPrint(
      '   Gateway features will be disabled until Firebase is configured',
    );
  }

  // Check if user has already completed setup
  final prefs = await SharedPreferences.getInstance();
  final bool isSetupComplete =
      prefs.getBool(AppConstants.keyIsSetupComplete) ?? false;

  // Initialize Services
  // Only init mesh if setup is complete (user has entered name)
  if (isSetupComplete) {
    await NativeMeshService().init();
  }
  await NotificationService().init();

  runApp(AfetYardimApp(initialRoute: isSetupComplete ? '/dashboard' : '/'));
}

class AfetYardimApp extends StatelessWidget {
  final String initialRoute;

  const AfetYardimApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    // Wrap with WithForegroundTask to keep service alive
    return WithForegroundTask(
      child: MaterialApp(
        navigatorKey: NavigationService.navigatorKey,
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        initialRoute: initialRoute,
        routes: {
          '/': (context) => const WelcomeScreen(),
          '/dashboard': (context) => const DashboardScreen(),
        },
      ),
    );
  }
}
