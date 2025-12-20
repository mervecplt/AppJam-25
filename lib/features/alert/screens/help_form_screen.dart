import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:torch_light/torch_light.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/native_mesh_service.dart';
import '../../../core/services/gateway_service.dart';
import '../../../core/models/mesh_message.dart';

class HelpFormScreen extends StatefulWidget {
  const HelpFormScreen({super.key});

  @override
  State<HelpFormScreen> createState() => _HelpFormScreenState();
}

class _HelpFormScreenState extends State<HelpFormScreen> {
  final GatewayService _gateway = GatewayService();
  final MapController _mapController = MapController();

  int _connectedDevices = 0;
  bool _isFlashOn = false;
  LatLng? _currentLocation;
  bool _isLoadingLocation = true;
  bool _isSendingHelp = false;

  @override
  void initState() {
    super.initState();
    _loadDeviceCount();
    _initLocation();
    _gateway.startSync(
      onMessageFromServer: (msg) {
        if (mounted) setState(() {});
      },
    );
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
      debugPrint('Location error: $e');
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }
  }

  @override
  void dispose() {
    if (_isFlashOn) {
      TorchLight.disableTorch();
    }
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
      debugPrint('Flash error: $e');
    }
  }

  Future<void> _sendHelpRequest() async {
    if (_isSendingHelp) return;

    setState(() => _isSendingHelp = true);

    final prefs = await SharedPreferences.getInstance();
    final userName = prefs.getString('user_name') ?? 'Bilinmeyen';

    final helpMsg = MeshMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}_help',
      type: 'DURUM',
      code: 'YARDIM',
      sender: userName,
      latitude: _currentLocation?.latitude,
      longitude: _currentLocation?.longitude,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    final success = await _gateway.sendToServer(helpMsg);

    setState(() => _isSendingHelp = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? '🆘 Yardım çağrısı gönderildi!'
                : '⏳ Yardım çağrısı kuyruğa alındı (internet bekleniyor)',
          ),
          backgroundColor: success ? Colors.green : Colors.orange,
        ),
      );
    }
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
                  color: Colors.black.withOpacity(0.3),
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
              color: Colors.blue.withOpacity(0.4),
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

                // Map
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: _isLoadingLocation
                          ? const Center(child: CircularProgressIndicator())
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
                ),

                const SizedBox(height: 20),

                // Yardım et! Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSendingHelp ? null : _sendHelpRequest,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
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
                        : Text(
                            'Yardım et !',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 12),

                // Offline rehber! Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      debugPrint('📖 Offline rehber! pressed');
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
                    child: Text(
                      'Offline  rehber!',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Flaş Aç! Button
                SizedBox(
                  width: double.infinity,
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
                          _isFlashOn ? 'Flaş Kapat' : 'Flaş Aç!',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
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
