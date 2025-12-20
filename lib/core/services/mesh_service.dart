import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../constants/app_constants.dart';
import '../utils/navigation_service.dart';
import 'foreground_task_service.dart';
import 'notification_service.dart';

class MeshService {
  // Singleton instance
  static final MeshService _instance = MeshService._internal();
  factory MeshService() => _instance;
  MeshService._internal();

  final Strategy _strategy = Strategy.P2P_CLUSTER;
  String? _deviceId;
  String? _userName;

  // State
  bool _isMeshActive = false;
  Map<String, dynamic>? _activeAlertPayload;

  final Map<String, String> _endpoints = {}; // endpointId -> Name
  final Map<String, bool> _connected = {}; // endpointId -> IsConnected
  final Set<String> _connecting =
      {}; // endpointIds we are currently trying to connect to
  final Set<String> _seenMessageIds = {}; // Deduplication

  final Random _random = Random();

  // Cached location for instant access
  double? _cachedLat;
  double? _cachedLon;
  Timer? _locationTimer;

  // Background retry timer
  Timer? _retryTimer;

  // Session timestamp - reject alerts created before this
  late int _sessionStartTime;

  // Public getter for connected device count
  int get connectedDeviceCount =>
      _connected.values.where((v) => v == true).length;

  // Initialize service
  Future<void> init() async {
    // Set session start time - reject any alerts older than this
    _sessionStartTime = DateTime.now().millisecondsSinceEpoch;

    // Clear any stale state
    _seenMessageIds.clear();
    _activeAlertPayload = null;

    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString(AppConstants.keyDeviceId) ?? const Uuid().v4();
    _userName = prefs.getString(AppConstants.keyUserName) ?? "Unknown";

    debugPrint("============== MESH INIT ==============");
    debugPrint("👤 Device ID: $_deviceId");
    debugPrint("👤 User Name: $_userName");
    debugPrint("🕐 Session started: $_sessionStartTime");
    debugPrint("=======================================");

    // Start caching location in background
    _startLocationCaching();
  }

  void _startLocationCaching() {
    // Get initial location immediately
    _updateCachedLocation();

    // Update location every 3 seconds for more accuracy
    _locationTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _updateCachedLocation();
    });
  }

  Future<void> _updateCachedLocation() async {
    try {
      // Try last known position first (instant)
      Position? position = await Geolocator.getLastKnownPosition();

      if (position != null) {
        _cachedLat = position.latitude;
        _cachedLon = position.longitude;
      }

      // Get current position with medium accuracy (faster than high)
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium, // Faster than high
          timeLimit: Duration(seconds: 3),
        ),
      );
      _cachedLat = position.latitude;
      _cachedLon = position.longitude;
      debugPrint("📍 Location: $_cachedLat, $_cachedLon");
    } catch (e) {
      // Silently fail - we have cached location
    }
  }

  // Start Advertising & Discovery
  Future<void> startMeshNetwork() async {
    debugPrint("🌐 STARTING MESH NETWORK 🌐");

    // Start foreground service to keep running in background
    await ForegroundTaskService().startForegroundTask();

    // FULL CLEANUP: Stop everything and clear state to avoid stale connections
    try {
      await Nearby().stopAdvertising();
      await Nearby().stopDiscovery();
      await Nearby().stopAllEndpoints();
    } catch (e) {
      debugPrint("Cleanup error (ignored): $e");
    }

    // Clear internal state
    _endpoints.clear();
    _connected.clear();
    _connecting.clear();

    // Small delay to let the system clean up
    await Future.delayed(const Duration(milliseconds: 500));

    _isMeshActive = true;

    // 1. Start Advertising
    try {
      // Use deviceId as part of name to ensure uniqueness for comparison
      final advertisingName = "${_userName ?? 'Unknown'}_$_deviceId";
      bool a = await Nearby().startAdvertising(
        advertisingName,
        _strategy,
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: _onConnectionResult,
        onDisconnected: _onDisconnected,
      );
      debugPrint("Advertising started: $a (Name: $advertisingName)");
    } catch (e) {
      debugPrint("Advertising error: $e");
    }

    // 2. Start Discovery
    try {
      bool d = await Nearby().startDiscovery(
        "${_userName ?? 'Unknown'}_$_deviceId",
        _strategy,
        onEndpointFound: _onEndpointFound,
        onEndpointLost: _onEndpointLost,
      );
      debugPrint("Discovery started: $d");
    } catch (e) {
      debugPrint("Discovery error: $e");
    }

    // NOTE: Removed background retry timer - nearby_connections requires Activity context
    // The foreground service keeps the app process alive, but we cannot call Nearby() from background
    // The mesh will stay active as long as the app was in foreground when it started
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  // Stop Mesh
  Future<void> stopMeshNetwork() async {
    _isMeshActive = false;
    try {
      await Nearby().stopAdvertising();
      await Nearby().stopDiscovery();
      await Nearby().stopAllEndpoints();
    } catch (e) {
      debugPrint("Stop mesh error: $e");
    }
    _endpoints.clear();
    _connected.clear();
    _connecting.clear();
    debugPrint("🛑 Mesh network stopped.");
  }

  // --- Emergency Logic ---

  // Store epicenter for AlertScreen to access
  double? epicenterLat;
  double? epicenterLon;
  double? distanceToEpicenter; // in km

  Future<void> broadcastEmergencyAlert() async {
    debugPrint("🚨 USER TRIGGERED EMERGENCY ALERT");

    // Use cached location for instant response
    final lat = _cachedLat;
    final lon = _cachedLon;
    debugPrint("📍 Using cached location: $lat, $lon");

    final msgId = "${DateTime.now().millisecondsSinceEpoch}_$_deviceId";
    final payload = {
      "id": msgId,
      "type": "ALERT",
      "sender": _userName,
      "deviceId": _deviceId,
      "timestamp": DateTime.now().millisecondsSinceEpoch,
      "latitude": lat,
      "longitude": lon,
    };

    // For originator, epicenter is self
    epicenterLat = lat;
    epicenterLon = lon;
    distanceToEpicenter = 0;

    _seenMessageIds.add(msgId);
    _activeAlertPayload = payload;
    _broadcastData(payload);
  }

  void cancelAlertState() {
    debugPrint("✅ Alert state cancelled locally.");
    _activeAlertPayload = null;
    epicenterLat = null;
    epicenterLon = null;
    distanceToEpicenter = null;
  }

  // --- Connection Logic ---

  void _onConnectionInitiated(String id, ConnectionInfo info) async {
    debugPrint("🔗 Connection initiated: ${info.endpointName} ($id)");
    _endpoints[id] = info.endpointName;

    // ALWAYS Auto-accept
    try {
      await Nearby().acceptConnection(
        id,
        onPayLoadRecieved: _onPayloadReceived,
        onPayloadTransferUpdate: (_, __) {},
      );
    } catch (e) {
      debugPrint("Accept connection error: $e");
    }
  }

  void _onConnectionResult(String id, Status status) {
    debugPrint("Connection result ($id): $status");
    _connecting.remove(id); // No longer connecting

    if (status == Status.CONNECTED) {
      _connected[id] = true;
      debugPrint("✅ Connected to $id. Total: $connectedDeviceCount devices");

      // Send a SYNC message to confirm mutual connection
      _sendPayloadTo(id, {"type": "SYNC", "deviceCount": connectedDeviceCount});

      // DO NOT sync alerts on connection - this causes false alerts
      // Alerts should only propagate when actually triggered by user
      // If we have an active alert, clear it since this is a fresh connection
      if (_activeAlertPayload != null) {
        debugPrint("⚠️ Clearing stale active alert on new connection");
        _activeAlertPayload = null;
      }
    } else {
      _connected[id] = false;
    }
  }

  void _onDisconnected(String id) {
    debugPrint("⚠️ Disconnected: $id");
    _connected[id] = false;
    _connecting.remove(id);
  }

  // --- Discovery Logic ---

  void _onEndpointFound(
    String endpointId,
    String endpointName,
    String serviceId,
  ) async {
    debugPrint("👀 Endpoint found: $endpointName ($endpointId)");
    _endpoints[endpointId] = endpointName;

    // Already connected or connecting?
    if (_connected[endpointId] == true || _connecting.contains(endpointId)) {
      debugPrint("Already connected or connecting to $endpointId. Skipping.");
      return;
    }

    // STRATEGY: Use the deviceId embedded in the name for deterministic initiator selection.
    // Format: "UserName_UUID"
    // Compare our full advertising name with theirs.
    final myFullName = "${_userName ?? 'Unknown'}_$_deviceId";

    if (myFullName.compareTo(endpointName) > 0) {
      // I am the initiator
      debugPrint("⚡ I will initiate connection to $endpointId");

      // Add random delay (50-250ms) to reduce collision probability
      final delay = _random.nextInt(200) + 50;
      await Future.delayed(Duration(milliseconds: delay));

      // Re-check state after delay
      if (_connected[endpointId] == true || _connecting.contains(endpointId)) {
        debugPrint("State changed, aborting connection to $endpointId");
        return;
      }

      _tryConnect(endpointId, endpointName, retries: 3);
    } else {
      // Wait for them to initiate
      debugPrint(
        "⏳ Waiting for $endpointId to initiate (their name is 'larger')",
      );
    }
  }

  void _tryConnect(
    String endpointId,
    String endpointName, {
    int retries = 1,
  }) async {
    if (_connected[endpointId] == true) return;

    _connecting.add(endpointId);
    debugPrint(
      "🔌 Attempting connection to $endpointId (Retries left: $retries)",
    );

    try {
      await Nearby().requestConnection(
        "${_userName ?? 'Unknown'}_$_deviceId",
        endpointId,
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: _onConnectionResult,
        onDisconnected: _onDisconnected,
      );
      debugPrint("✅ Connection request sent to $endpointId");
    } catch (e) {
      debugPrint("❌ Request connection error: $e");
      _connecting.remove(endpointId);

      // Retry on failure
      if (retries > 0) {
        final retryDelay = _random.nextInt(500) + 300;
        debugPrint(
          "🔄 Retrying connection to $endpointId in ${retryDelay}ms...",
        );
        await Future.delayed(Duration(milliseconds: retryDelay));

        // Final state check before retry
        if (_connected[endpointId] != true &&
            _endpoints.containsKey(endpointId)) {
          _tryConnect(endpointId, endpointName, retries: retries - 1);
        }
      }
    }
  }

  void _onEndpointLost(String? id) {
    debugPrint("Endpoint lost: $id");
    if (id != null) {
      _endpoints.remove(id);
      _connecting.remove(id);
    }
  }

  // --- Messaging Logic ---

  void _broadcastData(Map<String, dynamic> data) async {
    final targets = _connected.entries
        .where((e) => e.value == true)
        .map((e) => e.key)
        .toList();

    if (targets.isEmpty) {
      debugPrint("⚠️ No peers to broadcast to!");
      return;
    }

    debugPrint("Broadcasting to ${targets.length} peers");
    for (final id in targets) {
      _sendPayloadTo(id, data);
    }
  }

  void _sendPayloadTo(String id, Map<String, dynamic> data) async {
    try {
      final jsonStr = jsonEncode(data);
      await Nearby().sendBytesPayload(id, utf8.encode(jsonStr));
    } catch (e) {
      debugPrint("Send error ($id): $e");
    }
  }

  void _onPayloadReceived(String endId, Payload payload) async {
    debugPrint("📦 Payload received from $endId");
    if (payload.type != PayloadType.BYTES) return;

    final bytes = payload.bytes;
    if (bytes == null) return;

    try {
      final jsonStr = utf8.decode(bytes);
      debugPrint("📝 Decoded JSON: $jsonStr");

      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      final msgType = data['type'] as String?;

      // SYNC messages don't have an ID, handle separately
      if (msgType == 'SYNC') {
        debugPrint(
          "📡 Received SYNC from peer: ${data['deviceCount']} devices",
        );
        return; // Nothing to do, just acknowledgment
      }

      // For all other messages, require ID for deduplication
      final msgId = data['id'];
      if (msgId == null) {
        debugPrint("⚠️ Message without ID, ignoring");
        return;
      }

      if (_seenMessageIds.contains(msgId)) {
        debugPrint("♻️ Already seen message $msgId. Ignoring.");
        return;
      }

      _seenMessageIds.add(msgId);
      debugPrint("📨 PROCESSING NEW MESSAGE: $data");

      if (msgType == 'ALERT') {
        // No timestamp validation - phones may have different times
        debugPrint("❗ ALERT TYPE DETECTED. Triggering Alert...");

        // Extract epicenter location
        epicenterLat = (data['latitude'] as num?)?.toDouble();
        epicenterLon = (data['longitude'] as num?)?.toDouble();

        // Calculate distance to epicenter using cached location (instant)
        if (epicenterLat != null &&
            epicenterLon != null &&
            _cachedLat != null &&
            _cachedLon != null) {
          distanceToEpicenter =
              Geolocator.distanceBetween(
                _cachedLat!,
                _cachedLon!,
                epicenterLat!,
                epicenterLon!,
              ) /
              1000; // Convert to km
          debugPrint(
            "📏 Distance to epicenter: ${distanceToEpicenter?.toStringAsFixed(1)} km",
          );
        } else {
          debugPrint("⚠️ Could not calculate distance (missing location)");
          distanceToEpicenter = null;
        }

        // Show fullScreenIntent notification to wake phone from lock screen
        final senderName = data['sender'] as String?;
        NotificationService().showEarthquakeAlert(senderName: senderName);

        // Also navigate to alert screen (works when app is in foreground)
        NavigationService.triggerAlert();
        _activeAlertPayload = data;

        // Relay to others
        debugPrint("📢 Relaying Alert to others...");
        _relayToOthers(data, exceptId: endId);
      }
    } catch (e) {
      debugPrint("❌ Payload parsing error: $e");
    }
  }

  void _relayToOthers(Map<String, dynamic> data, {String? exceptId}) async {
    final targets = _connected.entries
        .where((e) => e.value == true && e.key != exceptId)
        .map((e) => e.key)
        .toList();

    for (final id in targets) {
      _sendPayloadTo(id, data);
    }
  }
}
