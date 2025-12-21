import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:torch_light/torch_light.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/native_mesh_service.dart';
import '../../../core/services/gateway_service.dart';
import '../../../core/models/mesh_message.dart';
import '../../offline_guide/screens/offline_guide_screen.dart';

// Map caching will be implemented with a simpler approach
// flutter_map_tile_caching has API compatibility issues

class HelpFormScreen extends StatefulWidget {
  final bool autoSend;

  const HelpFormScreen({super.key, this.autoSend = false});

  @override
  State<HelpFormScreen> createState() => _HelpFormScreenState();
}

class _HelpFormScreenState extends State<HelpFormScreen> {
  final GatewayService _gateway = GatewayService();
  final MapController _mapController = MapController();
  final AudioPlayer _whistlePlayer = AudioPlayer();

  int _connectedDevices = 0;
  bool _isFlashOn = false;
  bool _isWhistleOn = false;
  LatLng? _currentLocation;
  bool _isLoadingLocation = true;
  bool _isSendingHelp = false;
  bool _helpRequestSent = false; // Yardım isteği gönderildi mi?

  StreamSubscription? _statusSubscription;

  @override
  void initState() {
    super.initState();
    _loadDeviceCount();
    _initLocation();

    // Otomatik gönderim flag'i varsa, konum alındıktan sonra otomatik gönder
    if (widget.autoSend) {
      _scheduleAutoSend();
    }
    _gateway.startSync(
      onMessageFromServer: (msg) {
        if (mounted) setState(() {});
      },
    );

    // Listen for rescue status updates (P2P or Firebase)
    _statusSubscription = _gateway.activeRequestStatusStream.listen((isActive) {
      if (!isActive && mounted) {
        setState(() {
          _isSendingHelp = false;
          _helpRequestSent = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Yardım çağrınız kurtarıldı olarak güncellendi.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 5),
          ),
        );
      }
    });
  }

  Future<void> _loadDeviceCount() async {
    final count = await NativeMeshService().getConnectedCount();
    if (mounted) {
      setState(() => _connectedDevices = count);
    }
  }

  Future<void> _initLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) {
        setState(() {
          _currentLocation = LatLng(position.latitude, position.longitude);
          _isLoadingLocation = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }
  }

  void _scheduleAutoSend() {
    // Konum alındıktan sonra otomatik gönder
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && !_isSendingHelp) {
        // Snackbar ile kullanıcıya bilgi ver
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '5 dakika boyunca yanıt verilmedi - otomatik yardım çağrısı gönderiliyor...',
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 3),
          ),
        );
        // Yardım isteğini gönder
        _sendHelpRequest();
      }
    });
  }

  void _centerOnMyLocation() {
    if (_currentLocation != null) {
      _mapController.move(_currentLocation!, 15);
    }
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    if (_isFlashOn) {
      TorchLight.disableTorch();
    }
    if (_isWhistleOn) {
      _whistlePlayer.stop();
      Vibration.cancel();
    }
    _whistlePlayer.dispose();
    _gateway.stopSync();
    super.dispose();
  }

  void _toggleFlash() async {
    try {
      if (_isFlashOn) {
        await TorchLight.disableTorch();
      } else {
        await TorchLight.enableTorch();
      }
      setState(() => _isFlashOn = !_isFlashOn);
    } catch (e) {
      // Flash error
    }
  }

  void _toggleWhistle() async {
    setState(() => _isWhistleOn = !_isWhistleOn);
    if (_isWhistleOn) {
      // Düdük sesini çal (loop)
      await _whistlePlayer.setReleaseMode(ReleaseMode.loop);
      await _whistlePlayer.play(AssetSource('whistle.mp3'));
      // Titreşim de ekle
      Vibration.vibrate(pattern: [0, 500, 200, 500], repeat: 0);
    } else {
      await _whistlePlayer.stop();
      Vibration.cancel();
    }
  }

  Future<void> _sendHelpRequest() async {
    if (_isSendingHelp || _helpRequestSent) return;

    setState(() => _isSendingHelp = true);

    final prefs = await SharedPreferences.getInstance();
    final userName = prefs.getString('user_name') ?? 'Bilinmeyen';
    final deviceId = prefs.getString('device_id') ?? 'unknown';

    // Aktif yardım talebi var mı kontrol et
    final hasActiveRequest = prefs.getBool('active_help_request') ?? false;

    if (hasActiveRequest) {
      setState(() => _isSendingHelp = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Yardım talebiniz aktif. Kurtarılana kadar yeni istek gönderemezsiniz.',
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    final helpId = '${deviceId}_help_${DateTime.now().millisecondsSinceEpoch}';

    final helpMsg = MeshMessage(
      id: helpId,
      type: 'DURUM',
      code: 'YARDIM',
      sender: userName,
      userId: deviceId,
      latitude: _currentLocation?.latitude,
      longitude: _currentLocation?.longitude,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    final success = await _gateway.sendToServer(helpMsg);

    // Başarılı gönderimde aktif talep olarak işaretle
    if (success) {
      await prefs.setBool('active_help_request', true);
      await prefs.setString('active_help_request_id', helpMsg.id);
    }

    setState(() {
      _isSendingHelp = false;
      _helpRequestSent = true; // Buton disabled kalacak
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'Yardım çağrısı gönderildi!'
                : 'Yardım çağrısı kuyruğa alındı (internet bekleniyor)',
          ),
          backgroundColor: success ? Colors.green : Colors.orange,
        ),
      );
    }
  }

  void _openDetailedMap() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DetailedMapScreen(
          currentLocation: _currentLocation,
          helpRequests: _gateway.helpRequests,
        ),
      ),
    );
  }

  List<Marker> _buildHelpMarkers() {
    final markers = <Marker>[];

    for (final request in _gateway.helpRequests) {
      if (!request.hasLocation) continue;

      markers.add(
        Marker(
          point: LatLng(request.latitude!, request.longitude!),
          width: 50,
          height: 50,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.red.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Center(
              child: Icon(Icons.warning, color: Colors.white, size: 24),
            ),
          ),
        ),
      );
    }

    return markers;
  }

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
              color: Colors.blue.withValues(alpha: 0.4),
              blurRadius: 12,
              spreadRadius: 4,
            ),
          ],
        ),
        child: const Center(
          child: Icon(Icons.person, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final defaultLocation = _currentLocation ?? const LatLng(39.9334, 32.8597);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              children: [
                // Geri Butonu
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.arrow_back,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    const Spacer(),
                  ],
                ),

                const SizedBox(height: 10),

                // Device connection status
                Row(
                  children: [
                    Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.phone_android,
                        size: 40,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      '$_connectedDevices aygıt bağlandı',
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Map - Double tap to open detailed view
                Expanded(
                  child: GestureDetector(
                    onDoubleTap: _openDetailedMap,
                    child: Stack(
                      children: [
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: _isLoadingLocation
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : FlutterMap(
                                    mapController: _mapController,
                                    options: MapOptions(
                                      initialCenter: defaultLocation,
                                      initialZoom: 14,
                                      minZoom: 3,
                                      maxZoom: 18,
                                    ),
                                    children: [
                                      TileLayer(
                                        urlTemplate:
                                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                        userAgentPackageName:
                                            'com.example.banuappjam2025',
                                      ),
                                      MarkerLayer(
                                        markers: [
                                          ..._buildHelpMarkers(),
                                          if (_buildUserMarker() != null)
                                            _buildUserMarker()!,
                                        ],
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        // Hint overlay
                        Positioned(
                          bottom: 10,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Detay için çift tıklayın',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Konumuma dön butonu
                        Positioned(
                          bottom: 50,
                          right: 10,
                          child: FloatingActionButton.small(
                            heroTag: 'centerLocation',
                            backgroundColor: Colors.white,
                            onPressed: _centerOnMyLocation,
                            child: const Icon(
                              Icons.my_location,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Yardım Et Button (disabled after sent)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: (_isSendingHelp || _helpRequestSent)
                        ? null
                        : _sendHelpRequest,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _helpRequestSent
                          ? Colors.red.shade300
                          : Colors.white,
                      foregroundColor: _helpRequestSent
                          ? Colors.white
                          : Colors.black87,
                      disabledBackgroundColor: Colors.red.shade300,
                      disabledForegroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      elevation: 4,
                    ),
                    child: _isSendingHelp
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _helpRequestSent ? Icons.check : Icons.sos,
                                size: 24,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _helpRequestSent
                                    ? 'Yardım Bekleniyor'
                                    : 'Yardım Et',
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),

                const SizedBox(height: 12),

                // Offline rehber Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const OfflineGuideScreen(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      elevation: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.menu_book, size: 24),
                        const SizedBox(width: 8),
                        Text(
                          'Offline Rehber',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Düdük ve Flaş Butonları yan yana
                Row(
                  children: [
                    // Düdük Button
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _toggleWhistle,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isWhistleOn
                              ? const Color(0xFFFF9800)
                              : Colors.white,
                          foregroundColor: _isWhistleOn
                              ? Colors.white
                              : Colors.black87,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 4,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isWhistleOn
                                  ? Icons.campaign
                                  : Icons.campaign_outlined,
                              size: 24,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _isWhistleOn ? 'Kapat' : 'Düdük',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Flaş Button
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _toggleFlash,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isFlashOn
                              ? const Color(0xFF4CAF50)
                              : Colors.white,
                          foregroundColor: _isFlashOn
                              ? Colors.white
                              : Colors.black87,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 4,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isFlashOn
                                  ? Icons.flashlight_on
                                  : Icons.flashlight_off,
                              size: 24,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _isFlashOn ? 'Kapat' : 'Flaş',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Detailed Full Screen Map
class DetailedMapScreen extends StatefulWidget {
  final LatLng? currentLocation;
  final List<MeshMessage> helpRequests;

  const DetailedMapScreen({
    super.key,
    this.currentLocation,
    required this.helpRequests,
  });

  @override
  State<DetailedMapScreen> createState() => _DetailedMapScreenState();
}

class _DetailedMapScreenState extends State<DetailedMapScreen> {
  final MapController _mapController = MapController();
  MeshMessage? _selectedRequest;

  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    return Geolocator.distanceBetween(lat1, lon1, lat2, lon2) / 1000; // km
  }

  String _formatTime(int timestamp) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final diff = (now - timestamp) / 1000 / 60; // minutes
    if (diff < 1) return 'Az önce';
    if (diff < 60) return '${diff.floor()} dk önce';
    return '${(diff / 60).floor()} saat önce';
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // Help request markers
    for (final request in widget.helpRequests) {
      if (!request.hasLocation) continue;

      final isSelected = _selectedRequest?.id == request.id;

      markers.add(
        Marker(
          point: LatLng(request.latitude!, request.longitude!),
          width: isSelected ? 70 : 50,
          height: isSelected ? 70 : 50,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedRequest = _selectedRequest?.id == request.id
                    ? null
                    : request;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: Colors.red.shade600,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? Colors.yellow : Colors.white,
                  width: isSelected ? 4 : 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                        ? Colors.red.withValues(alpha: 0.6)
                        : Colors.black.withValues(alpha: 0.3),
                    blurRadius: isSelected ? 16 : 8,
                    spreadRadius: isSelected ? 4 : 0,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  Icons.warning,
                  color: Colors.white,
                  size: isSelected ? 36 : 24,
                ),
              ),
            ),
          ),
        ),
      );
    }

    // User location marker
    if (widget.currentLocation != null) {
      markers.add(
        Marker(
          point: widget.currentLocation!,
          width: 60,
          height: 60,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blue.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
              boxShadow: [
                BoxShadow(
                  color: Colors.blue.withValues(alpha: 0.5),
                  blurRadius: 16,
                  spreadRadius: 6,
                ),
              ],
            ),
            child: const Center(
              child: Icon(Icons.person, color: Colors.white, size: 32),
            ),
          ),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final defaultLocation =
        widget.currentLocation ?? const LatLng(39.9334, 32.8597);

    return Scaffold(
      body: Stack(
        children: [
          // Full screen map
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: defaultLocation,
              initialZoom: 13,
              minZoom: 3,
              maxZoom: 18,
              onTap: (_, __) {
                setState(() => _selectedRequest = null);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.banuappjam2025',
              ),
              MarkerLayer(markers: _buildMarkers()),
            ],
          ),

          // Top bar with back button and title
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.arrow_back,
                        size: 24,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning, color: Colors.red.shade600),
                          const SizedBox(width: 8),
                          Text(
                            '${widget.helpRequests.length} Yardım Çağrısı',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Selected request info card
          if (_selectedRequest != null)
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.sos,
                            color: Colors.red.shade700,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedRequest!.sender,
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Yardım istiyor!',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  color: Colors.red.shade600,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _selectedRequest = null),
                          child: const Icon(Icons.close, color: Colors.grey),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            icon: Icons.access_time,
                            label: 'Süre',
                            value: _formatTime(_selectedRequest!.timestamp),
                          ),
                        ),
                        if (widget.currentLocation != null &&
                            _selectedRequest!.hasLocation)
                          Expanded(
                            child: _buildInfoItem(
                              icon: Icons.straighten,
                              label: 'Uzaklık',
                              value:
                                  '${_calculateDistance(widget.currentLocation!.latitude, widget.currentLocation!.longitude, _selectedRequest!.latitude!, _selectedRequest!.longitude!).toStringAsFixed(1)} km',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          size: 16,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_selectedRequest!.latitude!.toStringAsFixed(4)}, ${_selectedRequest!.longitude!.toStringAsFixed(4)}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          // Legend
          Positioned(
            bottom: _selectedRequest != null ? 220 : 20,
            right: 16,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildLegendItem(Colors.red.shade600, 'Yardım Çağrısı'),
                  const SizedBox(height: 8),
                  _buildLegendItem(Colors.blue.shade600, 'Senin Konumun'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: Colors.grey.shade500,
              ),
            ),
            Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}
