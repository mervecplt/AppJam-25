import 'dart:async';
import 'dart:io';

class ConnectivityService {
  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;
  ConnectivityService._internal();

  bool _hasInternet = false;
  bool get hasInternet => _hasInternet;

  Timer? _checkTimer;
  bool get isMonitoring => _checkTimer != null && _checkTimer!.isActive;

  Future<void> startMonitoring() async {
    _checkTimer?.cancel();

    await _checkInternet();

    _checkTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _checkInternet(),
    );
  }

  void stopMonitoring() {
    _checkTimer?.cancel();
  }

  Future<void> _checkInternet() async {
    try {
      final result = await InternetAddress.lookup(
        'google.com',
      ).timeout(const Duration(seconds: 2));
      _hasInternet = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (e) {
      _hasInternet = false;
    }
  }

  Future<bool> checkNow() async {
    await _checkInternet();
    return _hasInternet;
  }
}
