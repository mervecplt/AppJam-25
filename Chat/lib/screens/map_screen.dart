import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/mesh_message.dart';
import '../services/location_service.dart';

// Harita ekranı - Yardım taleplerini gösterir
class MapScreen extends StatefulWidget {
  final List<MeshMessage> helpRequests;
  final List<MeshMessage> allMessages;
  final VoidCallback? onRefresh;

  const MapScreen({
    super.key,
    required this.helpRequests,
    required this.allMessages,
    this.onRefresh,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final LocationService _locationService = LocationService();
  final MapController _mapController = MapController();
  
  LatLng? _currentLocation;
  bool _isLoading = true;
  String? _selectedMarkerId;

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  Future<void> _initLocation() async {
    setState(() => _isLoading = true);
    
    final success = await _locationService.initialize();
    if (success && _locationService.hasLocation) {
      setState(() {
        _currentLocation = LatLng(
          _locationService.latitude!,
          _locationService.longitude!,
        );
      });
    }
    
    setState(() => _isLoading = false);
  }

  // Yardım taleplerinden marker'lar oluştur
  List<Marker> _buildHelpMarkers() {
    final markers = <Marker>[];
    
    for (final request in widget.helpRequests) {
      if (!request.hasLocation) continue;
      
      final isSelected = _selectedMarkerId == request.id;
      
      markers.add(
        Marker(
          point: LatLng(request.latitude!, request.longitude!),
          width: isSelected ? 60 : 50,
          height: isSelected ? 60 : 50,
          child: GestureDetector(
            onTap: () => _showMarkerInfo(request),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.red.shade600,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? Colors.yellow : Colors.white,
                  width: isSelected ? 4 : 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.warning_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
      );
    }
    
    return markers;
  }

  // Güvenli mesajlardan marker'lar oluştur
  List<Marker> _buildSafeMarkers() {
    final markers = <Marker>[];
    
    final safeMessages = widget.allMessages
        .where((m) => m.code == "GÜVENDEYIM" && m.hasLocation)
        .toList();
    
    for (final msg in safeMessages) {
      markers.add(
        Marker(
          point: LatLng(msg.latitude!, msg.longitude!),
          width: 40,
          height: 40,
          child: GestureDetector(
            onTap: () => _showMarkerInfo(msg),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.green.shade600,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.check,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      );
    }
    
    return markers;
  }

  // Kullanıcının konumunu gösteren marker
  Marker? _buildUserMarker() {
    if (_currentLocation == null) return null;
    
    return Marker(
      point: _currentLocation!,
      width: 50,
      height: 50,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.blue.shade600,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withOpacity(0.4),
              blurRadius: 12,
              spreadRadius: 4,
            ),
          ],
        ),
        child: const Center(
          child: Icon(
            Icons.person,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
    );
  }

  void _showMarkerInfo(MeshMessage message) {
    setState(() => _selectedMarkerId = message.id);
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: message.code == "YARDIM" 
                        ? Colors.red.shade100 
                        : Colors.green.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    message.code == "YARDIM" 
                        ? Icons.warning_rounded 
                        : Icons.check_circle,
                    color: message.code == "YARDIM" 
                        ? Colors.red.shade700 
                        : Colors.green.shade700,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.sender,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        message.code == "YARDIM" 
                            ? "🚨 Yardım İstiyor!" 
                            : "✅ Güvende",
                        style: TextStyle(
                          fontSize: 14,
                          color: message.code == "YARDIM" 
                              ? Colors.red.shade700 
                              : Colors.green.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.access_time, 
                    color: Colors.grey.shade600, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    "${message.ageInSeconds} saniye önce",
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 14,
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.location_on, 
                    color: Colors.grey.shade600, size: 20),
                  const SizedBox(width: 4),
                  Text(
                    "${message.latitude?.toStringAsFixed(4)}, ${message.longitude?.toStringAsFixed(4)}",
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            if (_currentLocation != null && message.hasLocation) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.straighten, 
                      color: Colors.blue.shade700, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      "Sana ${_calculateDistance(message).toStringAsFixed(0)} metre uzaklıkta",
                      style: TextStyle(
                        color: Colors.blue.shade700,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        ),
      ),
    ).whenComplete(() {
      setState(() => _selectedMarkerId = null);
    });
  }

  double _calculateDistance(MeshMessage message) {
    if (_currentLocation == null || !message.hasLocation) return 0;
    
    return _locationService.distanceBetween(
      _currentLocation!.latitude,
      _currentLocation!.longitude,
      message.latitude!,
      message.longitude!,
    );
  }

  void _centerOnUser() {
    if (_currentLocation != null) {
      _mapController.move(_currentLocation!, 15);
    }
  }

  void _fitAllMarkers() {
    final allPoints = <LatLng>[];
    
    if (_currentLocation != null) {
      allPoints.add(_currentLocation!);
    }
    
    for (final request in widget.helpRequests) {
      if (request.hasLocation) {
        allPoints.add(LatLng(request.latitude!, request.longitude!));
      }
    }
    
    if (allPoints.isEmpty) return;
    
    if (allPoints.length == 1) {
      _mapController.move(allPoints.first, 15);
    } else {
      // Tüm noktaları kapsayan bounds hesapla
      double minLat = allPoints.first.latitude;
      double maxLat = allPoints.first.latitude;
      double minLng = allPoints.first.longitude;
      double maxLng = allPoints.first.longitude;
      
      for (final point in allPoints) {
        if (point.latitude < minLat) minLat = point.latitude;
        if (point.latitude > maxLat) maxLat = point.latitude;
        if (point.longitude < minLng) minLng = point.longitude;
        if (point.longitude > maxLng) maxLng = point.longitude;
      }
      
      final bounds = LatLngBounds(
        LatLng(minLat, minLng),
        LatLng(maxLat, maxLng),
      );
      
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(50),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Varsayılan konum: Türkiye merkezi
    final defaultLocation = _currentLocation ?? const LatLng(39.9334, 32.8597);
    
    final helpCount = widget.helpRequests.where((r) => r.hasLocation).length;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text("🗺️ Yardım Haritası"),
        backgroundColor: Colors.red.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: "Yenile",
            onPressed: () {
              _initLocation();
              widget.onRefresh?.call();
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // Harita
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: defaultLocation,
              initialZoom: 13,
              minZoom: 3,
              maxZoom: 18,
            ),
            children: [
              // OpenStreetMap tile layer (ücretsiz, offline cache destekli)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.banuappjam2025',
                maxZoom: 19,
              ),
              
              // Marker'lar
              MarkerLayer(
                markers: [
                  ..._buildSafeMarkers(),
                  ..._buildHelpMarkers(),
                  if (_buildUserMarker() != null) _buildUserMarker()!,
                ],
              ),
            ],
          ),
          
          // Yükleniyor göstergesi
          if (_isLoading)
            Container(
              color: Colors.black26,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          
          // Üst bilgi paneli
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade100,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.warning, 
                      color: Colors.red.shade700, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "$helpCount Yardım Talebi",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.red.shade900,
                          ),
                        ),
                        Text(
                          helpCount == 0 
                              ? "Şu an aktif yardım talebi yok"
                              : "Haritada konumları görebilirsiniz",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          // Lejant
          Positioned(
            bottom: 100,
            left: 16,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLegendItem(Icons.warning, Colors.red, "Yardım"),
                  const SizedBox(height: 8),
                  _buildLegendItem(Icons.check, Colors.green, "Güvende"),
                  const SizedBox(height: 8),
                  _buildLegendItem(Icons.person, Colors.blue, "Sen"),
                ],
              ),
            ),
          ),
        ],
      ),
      
      // FAB'lar
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: "fit",
            onPressed: _fitAllMarkers,
            backgroundColor: Colors.white,
            child: Icon(Icons.zoom_out_map, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 8),
          FloatingActionButton(
            heroTag: "center",
            onPressed: _centerOnUser,
            backgroundColor: Colors.blue.shade600,
            child: const Icon(Icons.my_location, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(IconData icon, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 14),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }
}
