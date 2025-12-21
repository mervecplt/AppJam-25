import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:geolocator/geolocator.dart';
import '../constants/app_constants.dart';
import '../utils/navigation_service.dart';
import 'notification_service.dart';
import 'gateway_service.dart';

class NativeMeshService {
  static final NativeMeshService _instance = NativeMeshService._internal();
  factory NativeMeshService() => _instance;
  NativeMeshService._internal();

  static const _methodChannel = MethodChannel('com.trycatchme.lifelink/mesh');
  static const _alertEventChannel = EventChannel(
    'com.trycatchme.lifelink/alerts',
  );
  static const _connectionEventChannel = EventChannel(
    'com.trycatchme.lifelink/connections',
  );
  static const _chatEventChannel = EventChannel('com.trycatchme.lifelink/chat');
  static const _discoveryEventChannel = EventChannel(
    'com.trycatchme.lifelink/discovery',
  );

  String? _deviceId;
  String? _userName;
  int _connectedDeviceCount = 0;
  bool _isInitialized = false;

  StreamSubscription? _alertSubscription;
  StreamSubscription? _connectionSubscription;
  StreamSubscription? _chatSubscription;
  StreamSubscription? _discoverySubscription;

  Function(String, Map<String, dynamic>)? onChatMessageReceived;
  Function(String status, String? deviceName)? onDiscoveryStatusChanged;

  String _discoveryStatus = 'idle';
  String? _lastFoundDevice;

  final _discoveryStatusController =
      StreamController<Map<String, String?>>.broadcast();

  double? _cachedLat;
  double? _cachedLon;
  Timer? _locationTimer;

  int get connectedDeviceCount => _connectedDeviceCount;
  String get discoveryStatus => _discoveryStatus;
  String? get lastFoundDevice => _lastFoundDevice;
  Stream<Map<String, String?>> get discoveryStatusStream =>
      _discoveryStatusController.stream;

  Future<void> init() async {
    if (_isInitialized) return;

    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString(AppConstants.keyDeviceId) ?? const Uuid().v4();
    _userName = prefs.getString(AppConstants.keyUserName) ?? "Unknown";

    _alertSubscription = _alertEventChannel.receiveBroadcastStream().listen((
      data,
    ) {
      _handleNativeAlert(data as Map<dynamic, dynamic>);
    }, onError: (error) {});

    _connectionSubscription = _connectionEventChannel
        .receiveBroadcastStream()
        .listen((data) {
          _connectedDeviceCount = data as int;
        }, onError: (error) {});

    _chatSubscription = _chatEventChannel.receiveBroadcastStream().listen((
      data,
    ) {
      final mapData = Map<String, dynamic>.from(data as Map);
      final fromEndpoint = mapData.remove('fromEndpoint') as String? ?? '';
      final msgType = mapData['type'] as String? ?? '';

      if (msgType == 'HELP_RELAY') {
        _handleHelpRelay(mapData);
      } else {
        // Check if it's a rescue message or heartbeat
        final code = mapData['code'] as String? ?? '';
        if (code == 'KURTARILDI') {
          _handleHelpRelay(mapData);
        } else if (msgType == 'HEARTBEAT') {
          _handleHeartbeat(mapData);
        } else {
          onChatMessageReceived?.call(fromEndpoint, mapData);
        }
      }
    }, onError: (error) {});

    _discoverySubscription = _discoveryEventChannel
        .receiveBroadcastStream()
        .listen((data) {
          final mapData = Map<String, dynamic>.from(data as Map);
          final status = mapData['status'] as String? ?? 'idle';
          final deviceName = mapData['deviceName'] as String?;

          _discoveryStatus = status;
          _lastFoundDevice = deviceName;

          _discoveryStatusController.add({
            'status': status,
            'deviceName': deviceName,
          });
          onDiscoveryStatusChanged?.call(status, deviceName);
        }, onError: (error) {});

    _startLocationCaching();

    _isInitialized = true;

    Future.delayed(const Duration(seconds: 1), () {
      checkLaunchIntent();
    });
  }

  Future<void> checkLaunchIntent() async {
    try {
      final isFromAlert = await _methodChannel.invokeMethod<bool>(
        'checkLaunchIntent',
      );
      if (isFromAlert == true) {
        NavigationService.triggerAlert();
      }
    } catch (e) {
      // Failed to check launch intent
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
    } catch (e) {
      // Location update failed - using cached location
    }
  }

  void _handleNativeAlert(Map<dynamic, dynamic> alertData) {
    NavigationService.triggerAlert();
  }

  void _handleHelpRelay(Map<String, dynamic> data) {
    GatewayService().handleHelpRelay(data);
  }

  void _handleHeartbeat(Map<String, dynamic> data) {
    GatewayService().handleHeartbeat(data);
  }

  Future<void> startMeshNetwork() async {
    try {
      await _methodChannel.invokeMethod('startMesh', {
        'deviceId': _deviceId,
        'userName': _userName,
      });
    } catch (e) {
      // Failed to start native mesh
    }
  }

  Future<void> stopMeshNetwork() async {
    try {
      await _methodChannel.invokeMethod('stopMesh');
    } catch (e) {
      // Failed to stop native mesh
    }
  }

  Future<void> broadcastEmergencyAlert() async {
    try {
      await _methodChannel.invokeMethod('broadcastAlert', {
        'latitude': _cachedLat,
        'longitude': _cachedLon,
      });
    } catch (e) {
      // Failed to broadcast alert
    }
  }

  Future<int> getConnectedCount() async {
    try {
      final count = await _methodChannel.invokeMethod<int>('getConnectedCount');
      _connectedDeviceCount = count ?? 0;
      return _connectedDeviceCount;
    } catch (e) {
      return 0;
    }
  }

  Future<List<Map<String, dynamic>>> getConnectedDevices() async {
    try {
      final result = await _methodChannel.invokeMethod<List<dynamic>>(
        'getConnectedDevices',
      );
      if (result == null) return [];
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<int> getReachableCount() async {
    try {
      final count = await _methodChannel.invokeMethod<int>('getReachableCount');
      return count ?? 0;
    } catch (e) {
      return 0;
    }
  }

  Future<bool> sendDirectMessage(String endpointId, String jsonPayload) async {
    try {
      final success = await _methodChannel.invokeMethod<bool>(
        'sendDirectMessage',
        {'endpointId': endpointId, 'payload': jsonPayload},
      );
      return success ?? false;
    } catch (e) {
      return false;
    }
  }

  Future<void> broadcastMessage(String jsonPayload) async {
    try {
      await _methodChannel.invokeMethod('broadcastMessage', {
        'payload': jsonPayload,
      });
    } catch (e) {
      // Failed to broadcast message
    }
  }

  void dispose() {
    _alertSubscription?.cancel();
    _connectionSubscription?.cancel();
    _chatSubscription?.cancel();
    _discoverySubscription?.cancel();
    _discoveryStatusController.close();
    _locationTimer?.cancel();
  }
}
