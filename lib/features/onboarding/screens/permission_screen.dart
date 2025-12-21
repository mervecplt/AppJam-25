import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/constants/app_colors.dart';
import 'user_setup_screen.dart';

class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  bool _bluetoothEnabled = false;
  bool _locationEnabled = false;
  bool _notificationEnabled = false;
  bool _overlayEnabled = false;

  bool get _allPermissionsGranted =>
      _bluetoothEnabled &&
      _locationEnabled &&
      _notificationEnabled &&
      _overlayEnabled;

  @override
  void initState() {
    super.initState();
    _checkCurrentPermissions();
  }

  Future<void> _checkCurrentPermissions() async {
    final btStatus = await Permission.bluetoothConnect.status;
    final locStatus = await Permission.location.status;
    final notifStatus = await Permission.notification.status;
    final overlayStatus = await Permission.systemAlertWindow.status;

    setState(() {
      _bluetoothEnabled = btStatus.isGranted;
      _locationEnabled = locStatus.isGranted;
      _notificationEnabled = notifStatus.isGranted;
      _overlayEnabled = overlayStatus.isGranted;
    });
  }

  Future<void> _requestBluetooth() async {
    final statuses = await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.bluetoothAdvertise,
      Permission.nearbyWifiDevices,
    ].request();

    setState(() {
      _bluetoothEnabled =
          statuses[Permission.bluetoothConnect] == PermissionStatus.granted;
    });
  }

  Future<void> _requestLocation() async {
    final status = await Permission.location.request();
    setState(() {
      _locationEnabled = status.isGranted;
    });
  }

  Future<void> _requestNotification() async {
    final statuses = await [
      Permission.notification,
      Permission.ignoreBatteryOptimizations,
    ].request();

    setState(() {
      _notificationEnabled =
          statuses[Permission.notification] == PermissionStatus.granted;
    });
  }

  Future<void> _requestOverlay() async {
    final status = await Permission.systemAlertWindow.request();
    setState(() {
      _overlayEnabled = status.isGranted;
    });
  }

  void _showPermissionRequired() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Devam etmek için tüm izinleri aktif etmelisiniz!',
          style: GoogleFonts.poppins(),
        ),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              children: [
                const SizedBox(height: 60),

                // Title
                Text(
                  'Devam etmek için\ngerekli izinleri verin:',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.3,
                  ),
                ),

                const SizedBox(height: 50),

                // Permission toggles
                _buildPermissionItem(
                  icon: Icons.bluetooth,
                  title: 'Bluetooth Bağlantısı',
                  subtitle: 'Yakındaki cihazlarla iletişim için',
                  isEnabled: _bluetoothEnabled,
                  onTap: _requestBluetooth,
                ),
                const SizedBox(height: 16),
                _buildPermissionItem(
                  icon: Icons.location_on,
                  title: 'Konum Erişimi',
                  subtitle: 'Konumunuzu paylaşmak için',
                  isEnabled: _locationEnabled,
                  onTap: _requestLocation,
                ),
                const SizedBox(height: 16),
                _buildPermissionItem(
                  icon: Icons.notifications_active,
                  title: 'Bildirim İzni',
                  subtitle: 'Acil uyarıları almak için',
                  isEnabled: _notificationEnabled,
                  onTap: _requestNotification,
                ),
                const SizedBox(height: 16),
                _buildPermissionItem(
                  icon: Icons.layers,
                  title: 'Üstünde Göster',
                  subtitle: 'Acil durumda ekrana çıkmak için',
                  isEnabled: _overlayEnabled,
                  onTap: _requestOverlay,
                ),

                const Spacer(),

                // Progress dots
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildDot(true),
                    const SizedBox(width: 8),
                    _buildDot(true),
                    const SizedBox(width: 8),
                    _buildDot(false),
                  ],
                ),

                const SizedBox(height: 30),

                // İLERİ Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      if (_allPermissionsGranted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const UserSetupScreen(),
                          ),
                        );
                      } else {
                        _showPermissionRequired();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _allPermissionsGranted
                          ? AppColors.accent
                          : Colors.grey.shade400,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      elevation: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'İLERİ',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Icon(Icons.arrow_forward, size: 22),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDot(bool active) {
    return Container(
      width: active ? 20 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: active ? AppColors.accent : Colors.white.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  Widget _buildPermissionItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isEnabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: isEnabled ? null : onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isEnabled ? Colors.green : Colors.grey.shade300,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isEnabled ? Colors.green.shade100 : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: isEnabled ? Colors.green : AppColors.primaryEnd,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryEnd,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isEnabled ? Icons.check_circle : Icons.circle_outlined,
              color: isEnabled ? Colors.green : Colors.grey.shade400,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }
}
