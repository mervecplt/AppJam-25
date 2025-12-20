import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/navigation_service.dart';
import 'features/onboarding/screens/welcome_screen.dart';
import 'features/dashboard/screens/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Check if user has already completed setup
  final prefs = await SharedPreferences.getInstance();
  final bool isSetupComplete =
      prefs.getBool(AppConstants.keyIsSetupComplete) ?? false;

  runApp(AfetYardimApp(initialRoute: isSetupComplete ? '/dashboard' : '/'));
}

class AfetYardimApp extends StatelessWidget {
  final String initialRoute;

  const AfetYardimApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NavigationService.navigatorKey,
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      initialRoute: initialRoute,
      routes: {
        '/': (context) => const WelcomeScreen(),
        '/dashboard': (context) => const DashboardScreen(),
      },
      // Handle unknown routes
      onUnknownRoute: (settings) {
        return MaterialPageRoute(builder: (context) => const DashboardScreen());
      },
    );
  }
}
