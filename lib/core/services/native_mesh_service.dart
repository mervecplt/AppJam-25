import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:geolocator/geolocator.dart';
import '../constants/app_constants.dart';
import '../utils/navigation_service.dart';
import 'notification_service.dart';

/// Native Android Mesh Service - uses MethodChannel to communicate with NearbyMeshService.kt
/// This runs in a true Android ForegroundService and works even when app is closed.
class NativeMeshService {
  static final NativeMeshService _instance = NativeMeshService._internal();
  factory NativeMeshService() => _instance;
  NativeMeshService._internal();

  static const _methodChannel = MethodChannel(
    'com.example.banuappjam2025/mesh',
  );
  static const _alertEventChannel = EventChannel(
    'com.example.banuappjam2025/alerts',
  );
  static const _connectionEventChannel = EventChannel(
    'com.example.banuappjam2025/connections',
  );

  String? _deviceId;
  String? _userName;
  int _connectedDeviceCount = 0;
  bool _isInitialized = false;

  StreamSubscription? _alertSubscription;
  StreamSubscription? _connectionSubscription;

  // Cached location for instant access
  double? _cachedLat;
  double? _cachedLon;
  Timer? _locationTimer;

  int get connectedDeviceCount => _connectedDeviceCount;

  Future<void> init() async {
    if (_isInitialized) return;

    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString(AppConstants.keyDeviceId) ?? const Uuid().v4();
    _userName = prefs.getString(AppConstants.keyUserName) ?? "Unknown";

    debugPrint("============== NATIVE MESH INIT ==============");
    debugPrint("👤 Device ID: $_deviceId");
    debugPrint("👤 User Name: $_userName");
    debugPrint("===============================================");

    // Start listening for alerts from native service
    _alertSubscription = _alertEventChannel.receiveBroadcastStream().listen(
      (data) {
        debugPrint("🚨 NATIVE ALERT RECEIVED: $data");
        _handleNativeAlert(data as Map<dynamic, dynamic>);
      },
      onError: (error) {
        debugPrint("❌ Alert stream error: $error");
      },
    );

    // Start listening for connection count changes
    _connectionSubscription = _connectionEventChannel
        .receiveBroadcastStream()
        .listen(
          (data) {
            _connectedDeviceCount = data as int;
            debugPrint("📊 Connection count: $_connectedDeviceCount");
          },
          onError: (error) {
            debugPrint("❌ Connection stream error: $error");
          },
        );

    // Start caching location
    _startLocationCaching();

    _isInitialized = true;

    // Check if app was launched from alert notification
    // Check if app was launched from alert notification
    // Wait for App to initialize and Navigator to be ready
    Future.delayed(const Duration(seconds: 1), () {
      checkLaunchIntent();
    });
  }

  /// Check if app was launched from alert notification
  Future<void> checkLaunchIntent() async {
    try {
      final isFromAlert = await _methodChannel.invokeMethod<bool>(
        'checkLaunchIntent',
      );
      if (isFromAlert == true) {
        debugPrint(
          "🚨 App launched from alert notification - triggering alert!",
        );
        NavigationService.triggerAlert();
      }
    } catch (e) {
      debugPrint("❌ Failed to check launch intent: $e");
    }
  }

  void _startLocationCaching() {
    _updateCachedLocation();
    _locationTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _updateCachedLocation();
    });
  }

  Future<void> _updateCachedLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 2),
        ),
      );
      _cachedLat = position.latitude;
      _cachedLon = position.longitude;
      debugPrint("📍 Location: $_cachedLat, $_cachedLon");
    } catch (e) {
      // Silently fail - we have cached location
    }
  }

  void _handleNativeAlert(Map<dynamic, dynamic> alertData) {
    debugPrint("🚨 Processing native alert!");

    // Show notification and bring app to foreground
    final senderName = alertData['sender'] as String?;
    NotificationService().showEarthquakeAlert(senderName: senderName);

    // Trigger alert screen
    NavigationService.triggerAlert();
  }

  /// Start the native mesh service
  Future<void> startMeshNetwork() async {
    debugPrint("🌐 STARTING NATIVE MESH NETWORK 🌐");

    try {
      await _methodChannel.invokeMethod('startMesh', {
        'deviceId': _deviceId,
        'userName': _userName,
      });
      debugPrint("✅ Native mesh service started");
    } catch (e) {
      debugPrint("❌ Failed to start native mesh: $e");
    }
  }

  /// Stop the native mesh service
  Future<void> stopMeshNetwork() async {
    debugPrint("🛑 STOPPING NATIVE MESH NETWORK");

    try {
      await _methodChannel.invokeMethod('stopMesh');
      debugPrint("✅ Native mesh service stopped");
    } catch (e) {
      debugPrint("❌ Failed to stop native mesh: $e");
    }
  }

  /// Broadcast an emergency alert
  Future<void> broadcastEmergencyAlert() async {
    debugPrint("🚨 BROADCASTING EMERGENCY ALERT");

    try {
      await _methodChannel.invokeMethod('broadcastAlert', {
        'latitude': _cachedLat,
        'longitude': _cachedLon,
      });
      debugPrint("✅ Alert broadcast sent");
    } catch (e) {
      debugPrint("❌ Failed to broadcast alert: $e");
    }
  }

  /// Get current connected device count from native service
  Future<int> getConnectedCount() async {
    try {
      final count = await _methodChannel.invokeMethod<int>('getConnectedCount');
      _connectedDeviceCount = count ?? 0;
      return _connectedDeviceCount;
    } catch (e) {
      debugPrint("❌ Failed to get connected count: $e");
      return 0;
    }
  }

  /// Get list of connected devices with their info
  Future<List<Map<String, dynamic>>> getConnectedDevices() async {
    try {
      final result = await _methodChannel.invokeMethod<List<dynamic>>(
        'getConnectedDevices',
      );
      if (result == null) return [];
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      debugPrint("❌ Failed to get connected devices: $e");
      return [];
    }
  }

  /// Send a direct message to specific device
  Future<bool> sendDirectMessage(String endpointId, String jsonPayload) async {
    try {
      final success = await _methodChannel.invokeMethod<bool>(
        'sendDirectMessage',
        {'endpointId': endpointId, 'payload': jsonPayload},
      );
      return success ?? false;
    } catch (e) {
      debugPrint("❌ Failed to send direct message: $e");
      return false;
    }
  }

  /// Broadcast message to all connected devices
  Future<void> broadcastMessage(String jsonPayload) async {
    try {
      await _methodChannel.invokeMethod('broadcastMessage', {
        'payload': jsonPayload,
      });
    } catch (e) {
      debugPrint("❌ Failed to broadcast message: $e");
    }
  }

  void dispose() {
    _alertSubscription?.cancel();
    _connectionSubscription?.cancel();
    _locationTimer?.cancel();
  }
}
