import 'dart:async';
import 'connectivity_service.dart';
import 'api_service.dart';
import '../models/mesh_message.dart';

// Gateway servisi - Mesh ve internet arasında köprü
class GatewayService {
  static final GatewayService _instance = GatewayService._internal();
  factory GatewayService() => _instance;
  GatewayService._internal();

  final ConnectivityService _connectivity = ConnectivityService();
  Timer? _syncTimer;
  int? _lastFetchTimestamp;
  
  // Son işlenen mesaj timestamp'i (yinelenen mesajları önlemek için)
  int _lastProcessedTimestamp = 0;

  // Bekleyen mesaj kuyruğu (internet yoksa buraya at)
  final List<MeshMessage> _pendingQueue = [];

  // Gateway aktif mi?
  bool get isGatewayActive => _connectivity.hasInternet;

  // Sunucuyla senkronizasyonu başlat
  void startSync({
    Duration interval = const Duration(seconds: 5), // Daha hızlı test için 5 saniye
    Function(MeshMessage)? onMessageFromServer,
  }) {
    print('🚀 GatewayService.startSync() CALLED!');
    print('   Callback provided: ${onMessageFromServer != null}');
    
    _connectivity.startMonitoring();
    
    print('🔄 Gateway sync started (interval: ${interval.inSeconds}s)');
    
    // İlk sync'i hemen yap
    print('⏰ Scheduling immediate first sync...');
    _doSync(onMessageFromServer);
    
    _syncTimer = Timer.periodic(interval, (timer) async {
      print('⏰ Timer tick - running sync...');
      _doSync(onMessageFromServer);
    });
    
    print('✅ Gateway sync timer created');
  }
  
  // Sync işlemini yap
  Future<void> _doSync(Function(MeshMessage)? onMessageFromServer) async {
    print('🔍 _doSync() STARTED');
    print('   Has internet: ${_connectivity.hasInternet}');
    print('   Callback provided: ${onMessageFromServer != null}');
    
    if (!_connectivity.hasInternet) {
      print('⚠️ No internet, skipping sync');
      return;
    }

    // İlk sync: Son 5 dakika, sonrası: sadece yeni mesajlar
    final sinceTimestamp = _lastFetchTimestamp ?? 
        (DateTime.now().millisecondsSinceEpoch - (5 * 60 * 1000)); // 5 dk önce
    
    if (_isDebugMode) {
      final minutes = ((DateTime.now().millisecondsSinceEpoch - sinceTimestamp) / 60000).round();
      print('🔍 Gateway: Firestore sync (last $minutes minutes, lastProcessed: $_lastProcessedTimestamp)');
    }

    // 1. Bekleyen mesajları gönder
    await _flushPendingMessages();

    // 2. Sunucudan yeni mesajları al
    final messages = await ApiService.fetchNewMessages(
      since: sinceTimestamp,
    );

    print('📥 Gateway: Fetched ${messages.length} messages from Firestore');

    if (messages.isNotEmpty) {
      // En yeni mesajın timestamp'ini kaydet
      var newestTimestamp = sinceTimestamp;
      int processedCount = 0;
      
      for (var msg in messages) {
        // Zaten işlenmiş mesajları atla
        if (msg.timestamp <= _lastProcessedTimestamp) {
          print('⏩ Gateway: Skip duplicate - ${msg.code} from ${msg.sender} (ts: ${msg.timestamp})');
          continue;
        }
        
        print('✅ Gateway: NEW MESSAGE - ${msg.code} from ${msg.sender} (ts: ${msg.timestamp})');
        
        // Callback'i çağır - bu mesajı main.dart'a ilet
        if (onMessageFromServer != null) {
          print('� Gateway: Calling callback for ${msg.sender}...');
          onMessageFromServer(msg);
          processedCount++;
        } else {
          print('⚠️ Gateway: No callback registered!');
        }
        
        // En yeni timestamp'i güncelle
        if (msg.timestamp > newestTimestamp) {
          newestTimestamp = msg.timestamp;
        }
      }
      
      _lastFetchTimestamp = newestTimestamp;
      _lastProcessedTimestamp = newestTimestamp;
      
      print('🔄 Gateway: Processed $processedCount new messages');
    } else {
      // Mesaj yoksa da timestamp'i güncelle
      _lastFetchTimestamp = DateTime.now().millisecondsSinceEpoch;
      print('💤 Gateway: No new messages');
    }
  }

  // Senkronizasyonu durdur
  void stopSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    _connectivity.stopMonitoring();
    // NOT: _lastProcessedTimestamp'i sıfırlama - uygulamanın ömrü boyunca devam etsin
  }

  // Mesajı sunucuya gönder (internet yoksa kuyruğa at)
  Future<bool> sendToServer(MeshMessage message) async {
    if (!_connectivity.hasInternet) {
      _pendingQueue.add(message);
      if (_isDebugMode) {
        print('📦 Queue: ${message.code} (${_pendingQueue.length} pending)');
      }
      return false;
    }

    final success = await ApiService.sendMessage(message);
    
    if (success) {
      if (_isDebugMode) print('🌐 API: ${message.code} sent');
      return true;
    } else {
      _pendingQueue.add(message);
      return false;
    }
  }

  // Bekleyen mesajları gönder
  Future<void> _flushPendingMessages() async {
    if (_pendingQueue.isEmpty) return;

    if (_isDebugMode) {
      print('📤 Flushing ${_pendingQueue.length} pending messages...');
    }
    
    final toSend = List<MeshMessage>.from(_pendingQueue);
    _pendingQueue.clear();

    for (var msg in toSend) {
      final success = await ApiService.sendMessage(msg);
      if (!success) {
        _pendingQueue.add(msg); // Başarısız olanları tekrar kuyruğa at
      }
    }
  }

  // Bekleyen mesaj sayısı
  int get pendingCount => _pendingQueue.length;
  
  // Debug mode kontrolü
  bool get _isDebugMode {
    bool isDebug = false;
    assert(isDebug = true);
    return isDebug;
  }
}
