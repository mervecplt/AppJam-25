import 'package:geolocator/geolocator.dart';

// GPS konum servisi
class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  Position? _lastPosition;
  bool _isInitialized = false;

  // Son bilinen konum
  Position? get lastPosition => _lastPosition;
  
  // Konum var mı?
  bool get hasLocation => _lastPosition != null;
  
  // Enlem
  double? get latitude => _lastPosition?.latitude;
  
  // Boylam
  double? get longitude => _lastPosition?.longitude;

  // Konum servisini başlat ve izin iste
  Future<bool> initialize() async {
    if (_isInitialized) return true;
    
    try {
      // Konum servisi aktif mi?
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        print('📍 Konum servisi kapalı');
        return false;
      }

      // İzin kontrolü
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          print('📍 Konum izni reddedildi');
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        print('📍 Konum izni kalıcı olarak reddedildi');
        return false;
      }

      _isInitialized = true;
      print('📍 Konum servisi hazır');
      
      // İlk konumu al
      await updateLocation();
      
      return true;
    } catch (e) {
      print('📍 Konum servisi hatası: $e');
      return false;
    }
  }

  // Konumu güncelle
  Future<Position?> updateLocation() async {
    try {
      _lastPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      print('📍 Konum güncellendi: ${_lastPosition?.latitude}, ${_lastPosition?.longitude}');
      return _lastPosition;
    } catch (e) {
      print('📍 Konum alma hatası: $e');
      
      // Fallback: Son bilinen konumu dene
      try {
        _lastPosition = await Geolocator.getLastKnownPosition();
        if (_lastPosition != null) {
          print('📍 Son bilinen konum kullanıldı: ${_lastPosition?.latitude}, ${_lastPosition?.longitude}');
        }
      } catch (_) {}
      
      return _lastPosition;
    }
  }

  // Hızlı konum al (cache varsa cache'den, yoksa güncelle)
  Future<Position?> getQuickLocation() async {
    if (_lastPosition != null) {
      // Son 60 saniye içindeyse cache'den dön
      final age = DateTime.now().difference(_lastPosition!.timestamp).inSeconds;
      if (age < 60) {
        return _lastPosition;
      }
    }
    return await updateLocation();
  }

  // İki nokta arasındaki mesafeyi hesapla (metre)
  double distanceBetween(double lat1, double lng1, double lat2, double lng2) {
    return Geolocator.distanceBetween(lat1, lng1, lat2, lng2);
  }

  // Konum değişikliklerini dinle (real-time tracking için)
  Stream<Position> get positionStream {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // 10 metre hareket edilince güncelle
      ),
    );
  }
}
