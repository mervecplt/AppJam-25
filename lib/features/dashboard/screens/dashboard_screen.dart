import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:android_intent_plus/android_intent.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/navigation_service.dart';
import '../../../core/services/native_mesh_service.dart';
import '../../../core/services/gateway_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/models/mesh_message.dart';
import '../../settings/screens/settings_screen.dart';
import '../../chat/screens/conversations_screen.dart';
import '../../alert/screens/help_form_screen.dart';
import '../../../core/services/chat_service.dart';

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
  bool _hasInternet = false;
  int _connectedDevices = 0;
  int _reachableDevices = 0; // Mesh ağda toplam erişilebilir cihaz
  bool _afadMode = false;
  String _userName = '';

  // Store rescued request ID -> rescue timestamp (to allow new requests with same ID but newer timestamp)
  final Map<String, int> _rescuedRequestTimestamps = {};

  String _discoveryStatus = 'idle';
  String? _lastFoundDevice;
  StreamSubscription? _discoverySubscription;
  bool _hasActiveRequest = false;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    NativeMeshService().init().then((_) {
      NativeMeshService().startMeshNetwork();
      ChatService().initialize();
    });
    _loadUserData();
    _refreshData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _refreshData();
    });

    _gateway.startSync(
      onMessageFromServer: (msg) {
        if (mounted) setState(() {});
      },
    );

    _discoverySubscription = NativeMeshService().discoveryStatusStream.listen((
      data,
    ) {
      if (mounted) {
        setState(() {
          _discoveryStatus = data['status'] ?? 'idle';
          _lastFoundDevice = data['deviceName'];
        });
      }
    });
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _afadMode = prefs.getBool('afad_mode') ?? false;
      _userName = prefs.getString(AppConstants.keyUserName) ?? 'Kullanıcı';
      _hasActiveRequest = prefs.getBool('active_help_request') ?? false;
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _discoverySubscription?.cancel();
    _gateway.stopSync();
    super.dispose();
  }

  Future<void> _refreshData() async {
    try {
      final level = await _battery.batteryLevel;
      _batteryLevel = level;
    } catch (e) {
      // Battery error
    }

    try {
      final result = await Connectivity().checkConnectivity();
      _wifiOn = result.isNotEmpty && result.first == ConnectivityResult.wifi;
    } catch (e) {
      // Connectivity error
    }

    try {
      final adapterState = await FlutterBluePlus.adapterState.first;
      _bluetoothEnabled = adapterState == BluetoothAdapterState.on;
    } catch (e) {
      _bluetoothEnabled = false;
    }

    _connectedDevices = await NativeMeshService().getConnectedCount();
    _reachableDevices = await NativeMeshService().getReachableCount();

    _hasInternet = await ConnectivityService().checkNow();

    // Aktif yardım talebi kontrolü
    final prefs = await SharedPreferences.getInstance();
    _hasActiveRequest = prefs.getBool('active_help_request') ?? false;

    if (mounted) {
      setState(() {});
    }
  }

  Widget _buildActiveHelpCard() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const HelpFormScreen()),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.orange.shade400, Colors.red.shade400],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.red.withValues(alpha: 0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.sos, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Aktif Yardım Talebi',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Durumu görüntülemek için tıklayın',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white70,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _markAsRescued(MeshMessage request) async {
    // Use the original request's ID with _rescued suffix for proper tracking
    final rescuedMsg = MeshMessage(
      id: '${request.id}_rescued',
      type: 'DURUM',
      code: 'KURTARILDI',
      sender: 'AFAD',
      target: request.sender,
      refId: request.id,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    await _gateway.sendToServer(rescuedMsg);

    setState(() {
      // Store the rescue timestamp for this request ID
      _rescuedRequestTimestamps[request.id] = request.timestamp;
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
    // Filter: Show requests that either haven't been rescued, or have a newer timestamp than when we rescued them
    final activeRequests = _gateway.helpRequests.where((r) {
      final rescuedAtTimestamp = _rescuedRequestTimestamps[r.id];
      if (rescuedAtTimestamp == null) return true; // Never rescued this ID
      return r.timestamp > rescuedAtTimestamp; // New request after rescue
    }).toList();

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    _userName.isNotEmpty ? _userName[0].toUpperCase() : '?',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Merhaba, ${_userName.split(' ').first}',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    if (_afadMode)
                      Text(
                        'AFAD Modu Aktif',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.greenAccent,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings, color: Colors.white),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                _loadUserData();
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
                  // Ağ Durumu Kartı
                  _buildNetworkStatusCard(),

                  const SizedBox(height: 16),

                  // Hızlı Ayarlar (Wi-Fi, Bluetooth)
                  _buildQuickSettingsRow(),

                  const SizedBox(height: 20),

                  // AFAD Mode: Help Requests List
                  if (_afadMode) ...[
                    Text(
                      'Yardım Çağrıları (${activeRequests.length})',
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
                          color: Colors.white.withValues(alpha: 0.2),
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
                    const SizedBox(height: 20),
                  ],

                  // Mesajlar Butonu - Geliştirilmiş Tasarım
                  _buildMessagesCard(),

                  const SizedBox(height: 16),

                  // Aktif yardım talebi varsa göster
                  if (_hasActiveRequest) ...[
                    _buildActiveHelpCard(),
                    const SizedBox(height: 16),
                  ],

                  // Acil Durum Butonu
                  _buildEmergencyButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNetworkStatusCard() {
    // Discovery durumuna göre metin belirleme
    String statusText;
    Color statusColor;

    if (_connectedDevices > 0) {
      // Direkt bağlı ve mesh ağdaki toplam cihazları göster
      if (_reachableDevices > _connectedDevices) {
        statusText =
            '$_connectedDevices direkt, $_reachableDevices toplam cihaz';
      } else {
        statusText = '$_connectedDevices cihaz bağlı';
      }
      statusColor = Colors.greenAccent;
    } else {
      switch (_discoveryStatus) {
        case 'scanning':
          statusText = 'Taranıyor...';
          statusColor = Colors.orangeAccent;
          break;
        case 'found':
          statusText = 'Bulundu: ${_lastFoundDevice ?? "Cihaz"}';
          statusColor = Colors.lightBlueAccent;
          break;
        case 'connecting':
          statusText = 'Bağlanıyor: ${_lastFoundDevice ?? "Cihaz"}';
          statusColor = Colors.amberAccent;
          break;
        case 'disconnected':
          statusText = 'Bağlantı koptu: ${_lastFoundDevice ?? "Cihaz"}';
          statusColor = Colors.redAccent;
          break;
        case 'error':
          statusText = 'Hata oluştu';
          statusColor = Colors.redAccent;
          break;
        default:
          statusText = 'Ağ aranıyor...';
          statusColor = Colors.orangeAccent;
      }
    }

    // Aktif mod belirleme - Hibrit öncelikli
    String activeMode;
    Color modeColor;
    IconData modeIcon;

    if (_hasInternet && _connectedDevices > 0) {
      activeMode = 'Hibrit (Firebase + P2P)';
      modeColor = Colors.teal;
      modeIcon = Icons.sync_alt;
    } else if (_hasInternet) {
      // Sadece internet var
      activeMode = 'Firebase';
      modeColor = Colors.blue;
      modeIcon = Icons.cloud;
    } else if (_connectedDevices > 0) {
      // Sadece P2P var (WiFi Direct)
      activeMode = 'WiFi Direct P2P';
      modeColor = Colors.purple;
      modeIcon = Icons.wifi_tethering;
    } else {
      activeMode = 'Çevrimdışı';
      modeColor = Colors.grey;
      modeIcon = Icons.cloud_off;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  _connectedDevices > 0
                      ? Icons.wifi_tethering
                      : Icons.wifi_tethering_off,
                  color: _connectedDevices > 0 ? Colors.green : Colors.orange,
                  size: 32,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mesh Ağ Durumu',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      statusText,
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryEnd,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.battery_std,
                        size: 16,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '%$_batteryLevel',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _batteryLevel > 20 ? Colors.green : Colors.red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _connectedDevices > 0 ? 'AKTİF' : 'BEKLEMEDE',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: modeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: modeColor.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(modeIcon, color: modeColor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    activeMode,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: modeColor,
                    ),
                  ),
                ),
                // Internet durumu
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _hasInternet
                        ? Colors.green.withValues(alpha: 0.1)
                        : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.public,
                        size: 12,
                        color: _hasInternet ? Colors.green : Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _hasInternet ? 'Net' : 'Net',
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _hasInternet ? Colors.green : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                // P2P durumu - WiFi Direct
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _connectedDevices > 0
                        ? Colors.purple.withValues(alpha: 0.1)
                        : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_tethering,
                        size: 12,
                        color: _connectedDevices > 0
                            ? Colors.purple
                            : Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _connectedDevices > 0 ? 'P2P' : 'P2P',
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _connectedDevices > 0
                              ? Colors.purple
                              : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickSettingsRow() {
    return Row(
      children: [
        Expanded(
          child: _buildQuickSettingCard(
            icon: Icons.wifi,
            label: 'Wi-Fi',
            isActive: _wifiOn,
            onTap: _openWifiSettings,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildQuickSettingCard(
            icon: Icons.bluetooth,
            label: 'Bluetooth',
            isActive: _bluetoothEnabled,
            onTap: _openBluetoothSettings,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickSettingCard({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            if (isActive)
              BoxShadow(
                color: Colors.green.shade900.withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
          border: Border.all(
            color: isActive
                ? Colors.green
                : Colors.white.withValues(alpha: 0.3),
            width: 2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isActive ? Colors.green : Colors.white70,
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isActive ? AppColors.primaryEnd : Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openWifiSettings() async {
    const intent = AndroidIntent(action: 'android.settings.WIFI_SETTINGS');
    await intent.launch();
  }

  void _openBluetoothSettings() async {
    const intent = AndroidIntent(action: 'android.settings.BLUETOOTH_SETTINGS');
    await intent.launch();
  }

  Widget _buildMessagesCard() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ConversationsScreen()),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.white, Colors.grey.shade50],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.chat_bubble_rounded,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mesajlar',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryEnd,
                    ),
                  ),
                  Text(
                    _connectedDevices > 0
                        ? '$_connectedDevices kişiyle sohbet edebilirsin'
                        : 'Yakındaki cihazları bekliyor...',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.arrow_forward_ios,
                color: AppColors.accent,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmergencyButton() {
    return GestureDetector(
      onLongPress: () {
        NativeMeshService().broadcastEmergencyAlert();
        NavigationService.triggerAlert();
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: Colors.orange.shade600.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: Colors.orange.shade400.withValues(alpha: 0.5),
            width: 2,
          ),
        ),
        child: Column(
          children: [
            Icon(
              Icons.bug_report_rounded,
              color: Colors.orange.shade300,
              size: 32,
            ),
            const SizedBox(height: 8),
            Text(
              'TEST MODU',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.orange.shade300,
              ),
            ),
            Text(
              'Basılı tutarak test sinyali gönder',
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.white54),
            ),
          ],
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
            color: Colors.black.withValues(alpha: 0.1),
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
}
