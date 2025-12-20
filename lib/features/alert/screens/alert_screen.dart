import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:animate_do/animate_do.dart';
import 'package:vibration/vibration.dart';
import 'package:torch_light/torch_light.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/navigation_service.dart';
import 'help_form_screen.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _isWhistleOn = false;
  bool _isFlashOn = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _startAlarm();
  }

  void _startAlarm() async {
    bool? hasVibrator = await Vibration.hasVibrator();
    if (hasVibrator == true) {
      Vibration.vibrate(pattern: [0, 500, 500, 500, 500, 500], repeat: 0);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    Vibration.cancel();
    // Turn off flash if on
    if (_isFlashOn) {
      TorchLight.disableTorch();
    }
    super.dispose();
  }

  void _closeAlert() {
    debugPrint('✅ Alert closed - user is safe');
    NotificationService().cancelAlertNotification();
    NavigationService.closeAlert();
    Navigator.pop(context);
  }

  void _notSafe() {
    debugPrint('⚠️ User is NOT safe - opening help form');
    NotificationService().cancelAlertNotification();
    NavigationService.closeAlert();
    // Navigate to help form screen
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const HelpFormScreen()),
    );
  }

  void _toggleWhistle() {
    setState(() {
      _isWhistleOn = !_isWhistleOn;
    });

    if (_isWhistleOn) {
      debugPrint('🔊 Whistle ON - playing sound');
      // TODO: Start playing whistle sound
    } else {
      debugPrint('🔇 Whistle OFF - stopping sound');
      // TODO: Stop whistle sound
    }
  }

  void _toggleFlash() async {
    try {
      if (_isFlashOn) {
        await TorchLight.disableTorch();
      } else {
        await TorchLight.enableTorch();
      }
      setState(() {
        _isFlashOn = !_isFlashOn;
      });
      debugPrint(_isFlashOn ? '🔦 Flash ON' : '🔦 Flash OFF');
    } catch (e) {
      debugPrint('❌ Flash error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFFE53935), // Red background
        body: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),

              // Warning icon in white circle
              Pulse(
                infinite: true,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                    border: Border.all(color: Colors.white, width: 6),
                  ),
                  child: Center(
                    child: Container(
                      width: 100,
                      height: 90,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD54F), // Yellow
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(8),
                          topRight: Radius.circular(8),
                          bottomLeft: Radius.circular(40),
                          bottomRight: Radius.circular(40),
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          '!',
                          style: TextStyle(
                            fontSize: 60,
                            fontWeight: FontWeight.w900,
                            color: Colors.black87,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 40),

              // Location and magnitude text
              FadeInDown(
                child: Text(
                  "BALIKESİR'DE 3.5",
                  style: GoogleFonts.poppins(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 1,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              FadeInDown(
                delay: const Duration(milliseconds: 100),
                child: Text(
                  'DEPREM OLDU',
                  style: GoogleFonts.poppins(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 2,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              FadeInDown(
                delay: const Duration(milliseconds: 200),
                child: Text(
                  'GÜVENDE MİSİN?',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 1,
                  ),
                ),
              ),

              const Spacer(flex: 2),

              // Güvendeyim Button (cream/white)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 60),
                child: SlideInUp(
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _closeAlert,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFF8E1), // Cream
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        elevation: 4,
                      ),
                      child: Text(
                        'Güvendeyim',
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Değilim Button (dark)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 60),
                child: SlideInUp(
                  delay: const Duration(milliseconds: 100),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _notSafe,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF424242), // Dark gray
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        elevation: 4,
                      ),
                      child: Text(
                        'Değilim',
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const Spacer(flex: 1),

              // Whistle and Flash toggle buttons (centered at bottom)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Whistle button
                  GestureDetector(
                    onTap: _toggleWhistle,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isWhistleOn
                            ? const Color(0xFF4CAF50)
                            : Colors.white.withOpacity(0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.sports_score, // Whistle icon
                        size: 36,
                        color: _isWhistleOn
                            ? Colors.white
                            : const Color(0xFFE53935),
                      ),
                    ),
                  ),

                  const SizedBox(width: 30),

                  // Flash button
                  GestureDetector(
                    onTap: _toggleFlash,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isFlashOn
                            ? const Color(0xFF4CAF50)
                            : Colors.white.withOpacity(0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        _isFlashOn ? Icons.flashlight_on : Icons.flashlight_off,
                        size: 36,
                        color: _isFlashOn
                            ? Colors.white
                            : const Color(0xFFE53935),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }
}
