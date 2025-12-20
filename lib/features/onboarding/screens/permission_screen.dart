import 'package:flutter/material.dart';
import 'package:animate_do/animate_do.dart';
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
  bool _bluetoothGranted = false;
  bool _locationGranted = false;
  bool _microphoneGranted = false;
  bool _notificationGranted = false;

  Future<void> _requestPermissions() async {
    // Request all necessary permissions
    Map<Permission, PermissionStatus> statuses = await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.bluetoothAdvertise,
      Permission.location,
      Permission.microphone,
      Permission.notification,
      Permission.ignoreBatteryOptimizations,
    ].request();

    setState(() {
      _bluetoothGranted =
          statuses[Permission.bluetoothConnect] == PermissionStatus.granted;
      _locationGranted =
          statuses[Permission.location] == PermissionStatus.granted;
      _microphoneGranted =
          statuses[Permission.microphone] == PermissionStatus.granted;
      _notificationGranted =
          statuses[Permission.notification] == PermissionStatus.granted;
    });

    // For demo purposes, we will proceed even if permissions are denied,
    // but in a real app you'd block or show a dialog.
    // In this skeleton, we assume success or let user pass.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FadeInLeft(
              child: Text(
                'PERMISSIONS',
                style: GoogleFonts.outfit(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeInLeft(
              delay: const Duration(milliseconds: 200),
              child: Text(
                'To create a mesh network, we need access to your device\'s hardware.',
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 40),
            _buildPermissionItem(
              icon: Icons.bluetooth,
              title: 'Bluetooth & Nearby',
              isGranted: _bluetoothGranted,
              delay: 300,
            ),
            const SizedBox(height: 20),
            _buildPermissionItem(
              icon: Icons.location_on,
              title: 'Location',
              isGranted: _locationGranted,
              delay: 400,
            ),
            const SizedBox(height: 20),
            _buildPermissionItem(
              icon: Icons.mic,
              title: 'Microphone',
              isGranted: _microphoneGranted,
              delay: 500,
            ),
            const SizedBox(height: 20),
            _buildPermissionItem(
              icon: Icons.notifications_active,
              title: 'Notifications',
              isGranted: _notificationGranted,
              delay: 600,
            ),
            const SizedBox(height: 20),
            _buildPermissionItem(
              icon: Icons.battery_alert,
              title: 'Always On (Background)',
              isGranted:
                  true, // We assume true for now as ignoreBatteryOptimizations returns 'open settings' usually
              delay: 700,
            ),

            const Spacer(),
            FadeInUp(
              delay: const Duration(milliseconds: 800),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    await _requestPermissions();
                    if (!mounted) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const UserSetupScreen(),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: AppColors.primary),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  child: Text(
                    'GRANT PERMISSIONS',
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionItem({
    required IconData icon,
    required String title,
    required bool isGranted,
    required int delay,
  }) {
    return FadeInRight(
      delay: Duration(milliseconds: delay),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 16),
            Text(
              title,
              style: GoogleFonts.outfit(fontSize: 16, color: Colors.white),
            ),
            const Spacer(),
            Icon(
              isGranted ? Icons.check_circle : Icons.circle_outlined,
              color: isGranted ? AppColors.common : AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
