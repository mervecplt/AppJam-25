import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/navigation_service.dart';
import 'core/services/native_mesh_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/heartbeat_service.dart';
import 'features/onboarding/screens/welcome_screen.dart';
import 'features/dashboard/screens/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp();
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (e) {
    // Firebase initialization failed - gateway features disabled
  }

  final prefs = await SharedPreferences.getInstance();
  final bool isSetupComplete =
      prefs.getBool(AppConstants.keyIsSetupComplete) ?? false;

  if (isSetupComplete) {
    await NativeMeshService().init();
    HeartbeatService().start(); // Heartbeat servisini başlat
  }
  await NotificationService().init();

  runApp(AfetYardimApp(initialRoute: isSetupComplete ? '/dashboard' : '/'));
}

class AfetYardimApp extends StatelessWidget {
  final String initialRoute;

  const AfetYardimApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: MaterialApp(
        navigatorKey: NavigationService.navigatorKey,
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('tr', 'TR'), Locale('en', 'US')],
        locale: const Locale('tr', 'TR'),
        initialRoute: initialRoute,
        routes: {
          '/': (context) => const WelcomeScreen(),
          '/dashboard': (context) => const DashboardScreen(),
        },
      ),
    );
  }
}
