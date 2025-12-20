import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../utils/navigation_service.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    // Android settings
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const initSettings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        debugPrint("Notification clicked: ${response.payload}");
        // Navigate to alert screen when notification clicked
        if (response.payload == 'earthquake_alert') {
          NavigationService.triggerAlert();
        }
      },
    );

    // Create high-priority notification channel for alerts
    const androidChannel = AndroidNotificationChannel(
      'earthquake_alert',
      'Deprem Uyarıları',
      description: 'Kritik deprem uyarı bildirimleri',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(androidChannel);

    _initialized = true;
    debugPrint("NotificationService initialized");
  }

  // Show a high-priority earthquake alert notification AND bring app to foreground
  Future<void> showEarthquakeAlert({String? senderName}) async {
    // Use hide to avoid conflict
    const androidDetails = AndroidNotificationDetails(
      'earthquake_alert',
      'Deprem Uyarıları',
      channelDescription: 'Kritik deprem uyarı bildirimleri',
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true, // Wakes screen on locked device
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      enableVibration: true,
      ongoing: true, // Cannot be dismissed
      autoCancel: false,
    );

    const notificationDetails = NotificationDetails(android: androidDetails);

    const title = '🚨 DEPREM UYARISI!';
    final body = senderName != null
        ? '$senderName\'dan uyarı alındı. ÇÖMEL, KAPAN, TUTUN!'
        : 'Deprem tespit edildi! ÇÖMEL, KAPAN, TUTUN!';

    await _notifications.show(
      1, // Notification ID
      title,
      body,
      notificationDetails,
      payload: 'earthquake_alert',
    );

    // Also bring the app to foreground
    FlutterForegroundTask.launchApp();
  }

  // Cancel the alert notification (when "GÜVENDEYİM" is pressed)
  Future<void> cancelAlertNotification() async {
    await _notifications.cancel(1);
  }
}
