import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/navigation_service.dart';
import '../../../core/services/native_mesh_service.dart';
import '../../../core/services/gateway_service.dart';
import '../../../core/models/mesh_message.dart';
import '../../settings/screens/settings_screen.dart';
import '../../chat/screens/conversations_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final Battery _battery = Battery();
  final GatewayService _gateway = GatewayService();

  int _batteryLevel = 0;
  bool _wifiOn = false;
  bool _bluetoothEnabled = false;
  int _connectedDevices = 0;
  bool _afadMode = false;

  // Zaten yardım ettiklerim (tekrar gösterme)
  final Set<String> _helpedRequestIds = {};

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    NativeMeshService().init().then((_) {
      NativeMeshService().startMeshNetwork();
    });
    _loadAfadMode();
    _refreshData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _refreshData();
    });

    // Firebase sync başlat
    _gateway.startSync(
      onMessageFromServer: (msg) {
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _loadAfadMode() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _afadMode = prefs.getBool('afad_mode') ?? false;
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _gateway.stopSync();
    super.dispose();
  }

  Future<void> _refreshData() async {
    try {
      final level = await _battery.batteryLevel;
      _batteryLevel = level;
    } catch (e) {
      debugPrint("Battery error: $e");
    }

    try {
      final result = await Connectivity().checkConnectivity();
      _wifiOn = result.isNotEmpty && result.first == ConnectivityResult.wifi;
    } catch (e) {
      debugPrint("Connectivity error: $e");
    }

    try {
      final btStatus = await Permission.bluetoothConnect.status;
      _bluetoothEnabled = btStatus.isGranted;
    } catch (e) {
      debugPrint("Bluetooth status error: $e");
    }

    _connectedDevices = await NativeMeshService().getConnectedCount();

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _markAsRescued(MeshMessage request) async {
    // Kurtarıldı mesajı gönder
    final rescuedMsg = MeshMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}_rescued',
      type: 'DURUM',
      code: 'KURTARILDI',
      sender: 'AFAD', // TODO: Gerçek kullanıcı adını al
      target: request.sender,
      refId: request.id,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    await _gateway.sendToServer(rescuedMsg);

    setState(() {
      _helpedRequestIds.add(request.id);
      _gateway.removeHelpRequest(request.id);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${request.sender} kurtarıldı olarak işaretlendi'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Yardım taleplerini filtrele (daha önce yardım ettikleri gösterme)
    final activeRequests = _gateway.helpRequests
        .where((r) => !_helpedRequestIds.contains(r.id))
        .toList();

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            _afadMode ? '🛡️ AFAD Modu' : 'Ana Sayfa',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings, color: Colors.white),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                _loadAfadMode(); // Geri dönünce AFAD modunu yeniden yükle
              },
            ),
          ],
        ),
        extendBodyBehindAppBar: true,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status Grid - 2x2 cards
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 1.1,
                    children: [
                      _buildStatusCard(
                        icon: Icons.wifi,
                        label: 'Wi-Fi : ${_wifiOn ? "ON" : "OFF"}',
                      ),
                      _buildStatusCard(
                        icon: Icons.smartphone,
                        label: 'CİHAZ : $_connectedDevices',
                      ),
                      _buildStatusCard(
                        icon: Icons.bluetooth,
                        label: 'BT: ${_bluetoothEnabled ? "ON" : "OFF"}',
                      ),
                      _buildStatusCard(
                        icon: Icons.battery_std,
                        label: 'Pil : %$_batteryLevel',
                      ),
                    ],
                  ),

                  // AFAD Mode: Help Requests List
                  if (_afadMode) ...[
                    const SizedBox(height: 24),
                    Text(
                      '🚨 Yardım Çağrıları (${activeRequests.length})',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (activeRequests.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            'Aktif yardım çağrısı yok',
                            style: GoogleFonts.poppins(color: Colors.white70),
                          ),
                        ),
                      )
                    else
                      ...activeRequests.map(
                        (request) => _buildHelpRequestCard(request),
                      ),
                  ],

                  const SizedBox(height: 20),

                  // Messages Button
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ConversationsScreen(),
                        ),
                      );
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline,
                            color: AppColors.primaryEnd,
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Mesajlar',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryEnd,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$_connectedDevices cihaz',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Icon(
                            Icons.arrow_forward_ios,
                            color: Colors.grey.shade400,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Emergency Button
                  GestureDetector(
                    onLongPress: () {
                      NativeMeshService().broadcastEmergencyAlert();
                      NavigationService.triggerAlert();
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          'Acil durum için basılı tutun',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHelpRequestCard(MeshMessage request) {
    final minutes = (request.ageInSeconds / 60).floor();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.warning, color: Colors.red.shade700, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.sender,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$minutes dakika önce${request.hasLocation ? " • 📍 Konum var" : ""}',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => _markAsRescued(request),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Kurtarıldı',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard({required IconData icon, required String label}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300, width: 2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 32, color: AppColors.primaryEnd),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.primaryEnd,
            ),
          ),
        ],
      ),
    );
  }
}
