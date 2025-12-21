import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/native_mesh_service.dart';
import '../../../core/constants/app_colors.dart';

class NetworkDebugScreen extends StatefulWidget {
  const NetworkDebugScreen({super.key});

  @override
  State<NetworkDebugScreen> createState() => _NetworkDebugScreenState();
}

class _NetworkDebugScreenState extends State<NetworkDebugScreen> {
  Timer? _refreshTimer;

  int _connectedCount = 0;
  int _reachableCount = 0;
  List<Map<String, dynamic>> _connectedDevices = [];
  String _discoveryStatus = 'unknown';
  final _logs = <String>[];

  @override
  void initState() {
    super.initState();
    _refresh();
    _refreshTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refresh();
    });
    _addLog('Debug ekranı açıldı');
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _addLog(String message) {
    final timestamp = DateTime.now().toString().substring(11, 19);
    setState(() {
      _logs.insert(0, '[$timestamp] $message');
      if (_logs.length > 50) _logs.removeLast();
    });
  }

  Future<void> _refresh() async {
    final connected = await NativeMeshService().getConnectedCount();
    final reachable = await NativeMeshService().getReachableCount();
    final devices = await NativeMeshService().getConnectedDevices();
    final status = NativeMeshService().discoveryStatus;

    if (mounted) {
      setState(() {
        _connectedCount = connected;
        _reachableCount = reachable;
        _connectedDevices = devices;
        _discoveryStatus = status;
      });
    }
  }

  Future<void> _restartNetwork() async {
    _addLog('Ağ yeniden başlatılıyor...');
    await NativeMeshService().stopMeshNetwork();
    await Future.delayed(const Duration(seconds: 1));
    await NativeMeshService().startMeshNetwork();
    _addLog('Ağ yeniden başlatıldı');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Network Debug',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        backgroundColor: AppColors.primaryStart,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
            tooltip: 'Yenile',
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Status Card
                _buildCard(
                  'Bağlantı Durumu',
                  Icons.wifi_tethering,
                  Colors.green,
                  [
                    _buildStatusRow('Discovery', _discoveryStatus),
                    _buildStatusRow('Direkt Bağlı', '$_connectedCount cihaz'),
                    _buildStatusRow(
                      'Toplam Erişilebilir',
                      '$_reachableCount cihaz',
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Connected Devices Card
                _buildCard(
                  'Bağlı Cihazlar',
                  Icons.devices,
                  Colors.blue,
                  _connectedDevices.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Bağlı cihaz yok',
                              style: GoogleFonts.poppins(color: Colors.grey),
                            ),
                          ),
                        ]
                      : _connectedDevices
                            .map((device) => _buildDeviceRow(device))
                            .toList(),
                ),

                const SizedBox(height: 16),

                // Actions Card
                _buildCard('Hızlı İşlemler', Icons.flash_on, Colors.orange, [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _restartNetwork,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(
                            'Ağı Yeniden Başlat',
                            style: GoogleFonts.poppins(fontSize: 12),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            _addLog('Manuel broadcast test tetiklendi');
                          },
                          icon: const Icon(
                            Icons.broadcast_on_personal,
                            size: 18,
                          ),
                          label: Text(
                            'Test Broadcast',
                            style: GoogleFonts.poppins(fontSize: 12),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.purple,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),

                const SizedBox(height: 16),

                // Logs Card
                _buildCard('Log Kayıtları', Icons.terminal, Colors.grey, [
                  Container(
                    height: 200,
                    padding: const EdgeInsets.all(8),
                    child: ListView.builder(
                      itemCount: _logs.length,
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            _logs[index],
                            style: GoogleFonts.robotoMono(
                              fontSize: 11,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(
    String title,
    IconData icon,
    Color color,
    List<Widget> children,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _buildStatusRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(color: Colors.grey.shade600)),
          Text(value, style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildDeviceRow(Map<String, dynamic> device) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.phone_android, color: Colors.blue.shade600, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device['userName'] ?? 'Bilinmeyen',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(
                  'ID: ${device['endpointId'] ?? 'N/A'}',
                  style: GoogleFonts.robotoMono(
                    fontSize: 10,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.check_circle, color: Colors.green.shade400, size: 20),
        ],
      ),
    );
  }
}
