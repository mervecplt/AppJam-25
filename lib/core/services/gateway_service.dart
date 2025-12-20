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
  int _lastProcessedTimestamp = 0;

  final List<MeshMessage> _pendingQueue = [];

  // Yardım talepleri listesi
  final List<MeshMessage> helpRequests = [];

  bool get isGatewayActive => _connectivity.hasInternet;

  // Senkronizasyonu başlat
  void startSync({
    Duration interval = const Duration(seconds: 5),
    Function(MeshMessage)? onMessageFromServer,
  }) {
    _connectivity.startMonitoring();

    // İlk sync'i hemen yap
    _doSync(onMessageFromServer);

    _syncTimer = Timer.periodic(interval, (timer) async {
      _doSync(onMessageFromServer);
    });
  }

  Future<void> _doSync(Function(MeshMessage)? onMessageFromServer) async {
    if (!_connectivity.hasInternet) return;

    final sinceTimestamp =
        _lastFetchTimestamp ??
        (DateTime.now().millisecondsSinceEpoch - (5 * 60 * 1000));

    await _flushPendingMessages();

    final messages = await ApiService.fetchNewMessages(since: sinceTimestamp);

    if (messages.isNotEmpty) {
      var newestTimestamp = sinceTimestamp;

      for (var msg in messages) {
        if (msg.timestamp <= _lastProcessedTimestamp) continue;

        // YARDIM mesajlarını listeye ekle
        if (msg.code == "YARDIM") {
          if (!helpRequests.any((r) => r.id == msg.id)) {
            helpRequests.add(msg);
          }
        }

        onMessageFromServer?.call(msg);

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
    if (!_connectivity.hasInternet) {
      _pendingQueue.add(message);
      return false;
    }

    final success = await ApiService.sendMessage(message);

    if (!success) {
      _pendingQueue.add(message);
    }
    return success;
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

  // Yardım talebini listeden kaldır (kurtarıldı)
  void removeHelpRequest(String messageId) {
    helpRequests.removeWhere((r) => r.id == messageId);
  }
}
