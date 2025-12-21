import 'dart:async';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';
import 'native_mesh_service.dart';
import 'gateway_service.dart';
import 'connectivity_service.dart';
import 'api_service.dart';
import '../models/mesh_message.dart';

/// HeartbeatService - Periyodik konum ve durum yayını
/// 
/// Bu servis şunları yapar:
/// 1. Her 30 saniyede bir konum ve durum bilgisini yayınlar (P2P + Firebase)
/// 2. Aktif yardım talebi varsa, konumu günceller (yeni talep oluşturmaz)
/// 3. Dashboard'daki yardım taleplerini dinamik olarak günceller
class HeartbeatService {
  static final HeartbeatService _instance = HeartbeatService._internal();
  factory HeartbeatService() => _instance;
  HeartbeatService._internal();

  final NativeMeshService _mesh = NativeMeshService();
  final GatewayService _gateway = GatewayService();
  final ConnectivityService _connectivity = ConnectivityService();

  Timer? _heartbeatTimer;
  bool _isRunning = false;
  
  // Throttling: Son yardım talebinin zamanı
  int? _lastHelpRequestTime;
  static const int _helpRequestCooldownMs = 5 * 60 * 1000; // 5 dakika

  bool get isRunning => _isRunning;

  /// Heartbeat servisini başlat
  void start({Duration interval = const Duration(seconds: 30)}) {
    if (_isRunning) return;
    _isRunning = true;

    // İlk heartbeat'i hemen gönder
    _sendHeartbeat();

    // Periyodik heartbeat
    _heartbeatTimer = Timer.periodic(interval, (_) {
      _sendHeartbeat();
    });
  }

  /// Heartbeat servisini durdur
  void stop() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _isRunning = false;
  }

  /// Heartbeat gönder
  Future<void> _sendHeartbeat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userName = prefs.getString(AppConstants.keyUserName) ?? 'Bilinmeyen';
      final deviceId = prefs.getString(AppConstants.keyDeviceId) ?? '';
      final hasActiveRequest = prefs.getBool('active_help_request') ?? false;
      final activeRequestId = prefs.getString('active_help_request_id');

      // Konum al
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 5),
          ),
        );
      } catch (e) {
        // Konum alınamazsa null olarak devam et
      }

      // Heartbeat mesajı oluştur
      final heartbeatMsg = {
        'type': 'HEARTBEAT',
        'id': '${DateTime.now().millisecondsSinceEpoch}_hb_$deviceId',
        'sender': userName,
        'deviceId': deviceId,
        'latitude': position?.latitude,
        'longitude': position?.longitude,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'status': hasActiveRequest ? 'YARDIM' : 'GUVENDE',
        'activeRequestId': activeRequestId,
      };

      // P2P üzerinden yayınla
      _mesh.broadcastMessage(jsonEncode(heartbeatMsg));

      // Aktif yardım talebi varsa, Firebase'deki konumu da güncelle
      if (hasActiveRequest && activeRequestId != null && position != null) {
        await _updateHelpRequestLocation(activeRequestId, position);
      }
    } catch (e) {
      // Heartbeat hatası - sessizce devam et
    }
  }

  /// Firebase'deki yardım talebinin konumunu güncelle
  Future<void> _updateHelpRequestLocation(String requestId, Position position) async {
    if (!_connectivity.hasInternet) return;

    try {
      // Firestore'da mevcut belgeyi güncelle
      await ApiService.updateMessageLocation(
        requestId,
        position.latitude,
        position.longitude,
      );
    } catch (e) {
      // Güncelleme hatası - kritik değil
    }
  }

  /// Yardım talebi gönderilmeden önce throttling kontrolü
  bool canSendNewHelpRequest() {
    if (_lastHelpRequestTime == null) return true;
    
    final now = DateTime.now().millisecondsSinceEpoch;
    return (now - _lastHelpRequestTime!) > _helpRequestCooldownMs;
  }

  /// Yardım talebi gönderildiğinde çağrılır
  void markHelpRequestSent() {
    _lastHelpRequestTime = DateTime.now().millisecondsSinceEpoch;
  }

  /// Kalan bekleme süresini döndürür (saniye)
  int getRemainingCooldownSeconds() {
    if (_lastHelpRequestTime == null) return 0;
    
    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsed = now - _lastHelpRequestTime!;
    final remaining = _helpRequestCooldownMs - elapsed;
    
    return remaining > 0 ? (remaining / 1000).ceil() : 0;
  }
}
