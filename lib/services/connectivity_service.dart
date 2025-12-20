import 'dart:async';
import 'dart:io';

// İnternet bağlantısını kontrol eden servis
class ConnectivityService {
  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;
  ConnectivityService._internal();

  bool _hasInternet = false;
  bool get hasInternet => _hasInternet;

  Timer? _checkTimer;
  bool get isMonitoring => _checkTimer != null && _checkTimer!.isActive;

  // İnternet kontrolünü başlat (her 3 saniyede bir)
  Future<void> startMonitoring() async {
    print('🌐 ConnectivityService: Starting monitoring...');
    _checkTimer?.cancel();
    
    // İlk kontrolü hemen yap ve BEKLE
    await _checkInternet();
    print('🌐 ConnectivityService: Initial check done, hasInternet=$_hasInternet');

    _checkTimer = Timer.periodic(
      const Duration(seconds: 3), // 3 saniyede bir kontrol
      (_) => _checkInternet(),
    );
  }

  void stopMonitoring() {
    _checkTimer?.cancel();
  }

  // İnternet var mı kontrol et
  Future<void> _checkInternet() async {
    try {
      // Google DNS'e ping at (8.8.8.8)
      final result = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 2)); // Timeout ekle
      _hasInternet = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      print('🌐 Internet check: $_hasInternet');
    } catch (e) {
      _hasInternet = false;
      print('🌐 Internet check FAILED: $e');
    }
  }

  // Manuel kontrol (UI'dan tetiklenebilir)
  Future<bool> checkNow() async {
    await _checkInternet();
    return _hasInternet;
  }
}
