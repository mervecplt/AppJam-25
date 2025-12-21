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

    const androidSettings = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );

    const initSettings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == 'earthquake_alert') {
          NavigationService.triggerAlert();
        }
      },
    );

    const androidChannel = AndroidNotificationChannel(
      'lifelink_alerts',
      'LifeLink Uyarilari',
      description: 'Kritik afet uyari bildirimleri',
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
  }

  Future<void> showEarthquakeAlert({String? senderName}) async {
    const androidDetails = AndroidNotificationDetails(
      'earthquake_alert',
      'Afet Uyarilari',
      channelDescription: 'Kritik afet uyari bildirimleri',
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      enableVibration: true,
      ongoing: true,
      autoCancel: false,
    );

    const notificationDetails = NotificationDetails(android: androidDetails);

    const title = 'Afet uyarısı!';
    const body = 'Bolgenizde afet uyarısı tespit edildi. Güvende kalın!';

    await _notifications.show(
      1,
      title,
      body,
      notificationDetails,
      payload: 'earthquake_alert',
    );

    FlutterForegroundTask.launchApp();
  }

  Future<void> showSimpleNotification({
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'general_notifications',
      'Genel Bildirimler',
      channelDescription: 'Genel uygulama bildirimleri',
      importance: Importance.high,
      priority: Priority.high,
    );

    const notificationDetails = NotificationDetails(android: androidDetails);

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch % 100000,
      title,
      body,
      notificationDetails,
    );
  }

  Future<void> cancelAlertNotification() async {
    await _notifications.cancel(1);
  }
}
