import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'connectivity_service.dart';
import 'api_service.dart';
import 'native_mesh_service.dart';
import 'notification_service.dart';
import '../models/mesh_message.dart';

class GatewayService {
  static final GatewayService _instance = GatewayService._internal();
  factory GatewayService() => _instance;
  GatewayService._internal();

  final ConnectivityService _connectivity = ConnectivityService();
  final NativeMeshService _mesh = NativeMeshService();
  Timer? _syncTimer;
  int? _lastFetchTimestamp;
  int _lastProcessedTimestamp = 0;

  final List<MeshMessage> _pendingQueue = [];
  final Set<String> _processedRelayIds = {};

  final List<MeshMessage> helpRequests = [];

  bool get isGatewayActive => _connectivity.hasInternet;

  void startSync({
    Duration interval = const Duration(seconds: 5),
    Function(MeshMessage)? onMessageFromServer,
  }) {
    _connectivity.startMonitoring();

    // Load existing help requests from Firebase first
    _loadExistingHelpRequests();
    
    _doSync(onMessageFromServer);

    _syncTimer = Timer.periodic(interval, (timer) async {
      _doSync(onMessageFromServer);
    });
  }
  
  Future<void> _loadExistingHelpRequests() async {
    if (!_connectivity.hasInternet) return;
    
    try {
      final requests = await ApiService.fetchHelpRequests();
      for (var req in requests) {
        if (!helpRequests.any((r) => r.id == req.id)) {
          helpRequests.add(req);
        }
      }
    } catch (e) {
      // Silent fail - will retry on next sync
    }
  }
  
  Future<void> handleHelpRelay(Map<String, dynamic> data) async {
    final messageId = data['id'] as String?;
    if (messageId == null) return;
    
    if (_processedRelayIds.contains(messageId)) {
      return;
    }
    _processedRelayIds.add(messageId);
    
    final code = data['code'] as String? ?? 'YARDIM';
    final sender = data['sender'] as String? ?? 'Bilinmeyen';
    final userId = data['userId'] as String?;
    final lat = (data['latitude'] as num?)?.toDouble();
    final lng = (data['longitude'] as num?)?.toDouble();
    final timestamp = (data['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;

    // Create message with correct type (DURUM, not HELP_RELAY)
    final msg = MeshMessage(
      id: messageId,
      type: 'DURUM', // Always use DURUM for proper filtering
      code: code,
      sender: sender,
      userId: userId,
      target: data['target'] as String?,
      refId: data['refId'] as String?,
      latitude: lat,
      longitude: lng,
      timestamp: timestamp,
    );

    // If this is a YARDIM request, add or update local list for AFAD panel display
    if (code == 'YARDIM') {
      final index = helpRequests.indexWhere((r) => r.id == messageId);
      if (index != -1) {
        helpRequests[index] = msg; // Update with better location/timestamp
      } else {
        helpRequests.add(msg);
      }
    }
    
    if (_connectivity.hasInternet) {
      await ApiService.sendMessage(msg);
    } else {
      _mesh.broadcastMessage(jsonEncode(data));
    }

    // Check for rescue confirmation
    if (code == 'KURTARILDI') {
      final refId = data['refId'] as String?;
      if (refId != null) {
        _checkAndClearActiveRequest(refId);
        // Clear the rescued request from processed IDs so new request can be sent
        _processedRelayIds.remove(refId);
        // Also remove from helpRequests list
        helpRequests.removeWhere((r) => r.id == refId);
      }
    }
  }

  final _activeRequestStatusController = StreamController<bool>.broadcast();
  Stream<bool> get activeRequestStatusStream => _activeRequestStatusController.stream;

  Future<void> _checkAndClearActiveRequest(String rescuedRequestId) async {
    final prefs = await SharedPreferences.getInstance();
    final myRequestId = prefs.getString('active_help_request_id');

    if (myRequestId == rescuedRequestId) {
      await prefs.setBool('active_help_request', false);
      await prefs.remove('active_help_request_id');

      NotificationService().showSimpleNotification(
        title: 'Müjde!',
        body: 'Yardım çağrınız alındı ve durumunuz KURTARILDI olarak güncellendi.',
      );
      
      _activeRequestStatusController.add(false);
    }
  }

  /// Heartbeat mesajlarını işle - konum güncellemesi için
  Future<void> handleHeartbeat(Map<String, dynamic> data) async {
    final status = data['status'] as String?;
    final activeRequestId = data['activeRequestId'] as String?;
    final lat = (data['latitude'] as num?)?.toDouble();
    final lng = (data['longitude'] as num?)?.toDouble();
    final sender = data['sender'] as String? ?? 'Bilinmeyen';
    final deviceId = data['deviceId'] as String?;
    final timestamp = (data['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;

    // Eğer bu kişi YARDIM durumundaysa ve konumu varsa
    if (status == 'YARDIM' && activeRequestId != null && lat != null && lng != null) {
      // Mevcut yardım listesinde bu kişiyi bul ve güncelle
      final existingIndex = helpRequests.indexWhere((r) => r.id == activeRequestId);
      
      if (existingIndex != -1) {
        // Mevcut isteğin konumunu güncelle
        final updated = MeshMessage(
          id: helpRequests[existingIndex].id,
          type: helpRequests[existingIndex].type,
          code: helpRequests[existingIndex].code,
          sender: sender,
          userId: deviceId,
          latitude: lat,
          longitude: lng,
          timestamp: timestamp,
        );
        helpRequests[existingIndex] = updated;
      } else {
        // Yeni yardım isteği olarak ekle (daha önce görmediysek)
        final newRequest = MeshMessage(
          id: activeRequestId,
          type: 'DURUM',
          code: 'YARDIM',
          sender: sender,
          userId: deviceId,
          latitude: lat,
          longitude: lng,
          timestamp: timestamp,
        );
        helpRequests.add(newRequest);
      }

      // Firebase'i de güncelle (eğer internet varsa)
      if (_connectivity.hasInternet) {
        await ApiService.updateMessageLocation(activeRequestId, lat, lng);
      }
    }
  }

  Future<void> _doSync(Function(MeshMessage)? onMessageFromServer) async {
    if (!_connectivity.hasInternet) return;

    final sinceTimestamp =
        _lastFetchTimestamp ??
        (DateTime.now().millisecondsSinceEpoch - (5 * 60 * 1000));

    await _flushPendingMessages();

    // Explicitly check if MY active request has been rescued (deep check)
    final prefs = await SharedPreferences.getInstance();
    final myRequestId = prefs.getString('active_help_request_id');
    if (myRequestId != null) {
      final rescueMsg = await ApiService.checkRescueStatus(myRequestId);
      if (rescueMsg != null) {
        // We are rescued!
        _checkAndClearActiveRequest(myRequestId);
        if (rescueMsg.refId != null) {
           _processedRelayIds.remove(rescueMsg.refId);
           helpRequests.removeWhere((r) => r.id == rescueMsg.refId);
        }
      }
    }

    final messages = await ApiService.fetchNewMessages(since: sinceTimestamp);

    if (messages.isNotEmpty) {
      var newestTimestamp = sinceTimestamp;

      for (var msg in messages) {
        if (msg.timestamp <= _lastProcessedTimestamp) continue;

        if (msg.code == "YARDIM") {
          final index = helpRequests.indexWhere((r) => r.id == msg.id);
          if (index != -1) {
            helpRequests[index] = msg;
          } else {
            helpRequests.add(msg);
          }
        }

        onMessageFromServer?.call(msg);

        // Check for rescue confirmation from server
        if (msg.code == 'KURTARILDI' && msg.refId != null) {
          _checkAndClearActiveRequest(msg.refId!);
          // Clear the rescued request from processed IDs so new request can be sent
          _processedRelayIds.remove(msg.refId);
          // Remove from helpRequests list
          helpRequests.removeWhere((r) => r.id == msg.refId);
        }

        if (msg.timestamp > newestTimestamp) {
          newestTimestamp = msg.timestamp;
        }
      }

      _lastFetchTimestamp = newestTimestamp;
      _lastProcessedTimestamp = newestTimestamp;
    } else {
      _lastFetchTimestamp = DateTime.now().millisecondsSinceEpoch;
    }
  }

  void stopSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    _connectivity.stopMonitoring();
  }

  Future<bool> sendToServer(MeshMessage message) async {
    if (message.code == 'YARDIM' || message.code == 'KURTARILDI') {
      _broadcastHelpViaP2P(message);
    }
    
    if (!_connectivity.hasInternet) {
      _pendingQueue.add(message);
      return true;
    }

    final success = await ApiService.sendMessage(message);

    if (!success) {
      _pendingQueue.add(message);
    }
    return success;
  }
  
  void _broadcastHelpViaP2P(MeshMessage message) {
    final relayData = {
      'type': 'HELP_RELAY',
      'id': message.id,
      'code': message.code,
      'sender': message.sender,
      'userId': message.userId,
      'latitude': message.latitude,
      'longitude': message.longitude,
      'timestamp': message.timestamp,
      'target': message.target,
      'refId': message.refId,
    };
    
    _mesh.broadcastMessage(jsonEncode(relayData));
  }

  Future<void> _flushPendingMessages() async {
    if (_pendingQueue.isEmpty) return;

    final toSend = List<MeshMessage>.from(_pendingQueue);
    _pendingQueue.clear();

    for (var msg in toSend) {
      final success = await ApiService.sendMessage(msg);
      if (!success) {
        _pendingQueue.add(msg);
      }
    }
  }

  int get pendingCount => _pendingQueue.length;

  Future<void> removeHelpRequest(String messageId) async {
    helpRequests.removeWhere((r) => r.id == messageId);
    // Also clear from processed IDs to allow new requests with same ID (since we use deviceId_help)
    _processedRelayIds.remove(messageId);
    
    final prefs = await SharedPreferences.getInstance();
    final myRequestId = prefs.getString('active_help_request_id');
    if (myRequestId == messageId) {
      await prefs.setBool('active_help_request', false);
      await prefs.remove('active_help_request_id');
    }
    
    await ApiService.deleteMessage(messageId);
  }
}
