import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

// Top-level callback for foreground task
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(MeshTaskHandler());
}

class MeshTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint("🚀 Foreground task started - keeping app alive");
    // NOTE: We cannot call nearby_connections from here because it requires Activity context
    // The mesh network is managed from the app's foreground state
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    debugPrint("🔄 Foreground task heartbeat - app is active in background");
    // NOTE: Cannot restart mesh from here - Activity must be active
    // This heartbeat just keeps the foreground service alive
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isAppTerminated) async {
    debugPrint(
      "🛑 Foreground task destroyed (appTerminated: $isAppTerminated)",
    );
  }

  @override
  void onReceiveData(Object data) {
    debugPrint("📨 Foreground task received data: $data");
  }

  @override
  void onNotificationButtonPressed(String id) {
    debugPrint("🔘 Notification button pressed: $id");
  }

  @override
  void onNotificationPressed() {
    debugPrint("📲 Notification pressed - opening app");
    FlutterForegroundTask.launchApp();
  }

  @override
  void onNotificationDismissed() {
    debugPrint("❌ Notification dismissed");
  }
}

class ForegroundTaskService {
  static final ForegroundTaskService _instance =
      ForegroundTaskService._internal();
  factory ForegroundTaskService() => _instance;
  ForegroundTaskService._internal();

  bool _isInitialized = false;

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'mesh_network_channel',
        channelName: 'Mesh Network Service',
        channelDescription: 'Afet yardım ağı aktif',
        channelImportance: NotificationChannelImportance.HIGH,
        priority: NotificationPriority.HIGH,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(
          30000, // Every 30 seconds
        ),
        autoRunOnBoot: false, // Cannot run on boot - needs Activity
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );

    debugPrint("✅ ForegroundTaskService initialized");
  }

  Future<bool> startForegroundTask() async {
    // Initialize if not done
    await init();

    if (await FlutterForegroundTask.isRunningService) {
      debugPrint("⚠️ Foreground service already running");
      return true;
    }

    final result = await FlutterForegroundTask.startService(
      serviceId: 256,
      notificationTitle: 'AfetYardım Aktif',
      notificationText: 'Mesh ağına bağlı - arka planda çalışıyor',
      callback: startCallback,
    );

    debugPrint("🚀 Started foreground service: $result");
    return true;
  }

  Future<void> stopForegroundTask() async {
    await FlutterForegroundTask.stopService();
    debugPrint("🛑 Stopped foreground service");
  }

  Future<bool> isRunning() async {
    return await FlutterForegroundTask.isRunningService;
  }
}
