import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:animate_do/animate_do.dart';
import 'package:vibration/vibration.dart';
import 'package:torch_light/torch_light.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/navigation_service.dart';
import 'help_form_screen.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _pulseController;
  final AudioPlayer _audioPlayer = AudioPlayer();
  Timer? _volumeTimer;
  Timer? _focusTimer;
  Timer? _vibrationTimer;
  Timer? _autoHelpTimer;
  double _currentVolume = 0.2; // Başlangıç ses %20
  bool _isWhistleOn = false;
  bool _isFlashOn = false;
  bool _autoHelpSent = false;

  static const _methodChannel = MethodChannel('com.trycatchme.lifelink/alert');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _startAlarm();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Uygulama arka plana giderse hemen öne getir
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _bringToFront();
    }
  }

  Future<void> _bringToFront() async {
    try {
      await _methodChannel.invokeMethod('bringToFront');
    } catch (e) {
      // Platform kodu yoksa sessizce geç
    }
  }

  Future<void> _setSystemVolume(double volume) async {
    try {
      await _methodChannel.invokeMethod('setSystemVolume', {'volume': volume});
    } catch (e) {
      // Platform kodu yoksa sessizce geç
    }
  }

  void _startAlarm() async {
    // Sistem navigasyonunu engelle (home, recent apps vs.)
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // Mevcut sistem sesini al ve oradan başla
    try {
      await _methodChannel.invokeMethod<int>('getMaxVolume');
    } catch (e) {
      _currentVolume = 0.5; // Hata durumunda %50'den başla
    }

    // Alarm sesini mevcut ses seviyesiyle başlat (loop)
    await _audioPlayer.setVolume(_currentVolume);
    await _audioPlayer.setReleaseMode(ReleaseMode.loop);
    await _audioPlayer.play(AssetSource('alarm.mp3'));

    // Sistem sesini de aynı seviyede başlat
    _setSystemVolume(_currentVolume);

    // Sesi yavaş yavaş artır (mevcut seviyeden %100'e)
    // Her 2 saniyede ~%1 artır
    _volumeTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (_currentVolume < 1.0) {
        _currentVolume += 0.01; // Her 2 saniyede %1 artır
        if (_currentVolume > 1.0) _currentVolume = 1.0;
        _audioPlayer.setVolume(_currentVolume);
        _setSystemVolume(_currentVolume); // Sistem sesini de artır
      } else {
        timer.cancel();
      }
    });

    // 5 dakika (300 saniye) sonra otomatik yardım sinyali gönder
    _autoHelpTimer = Timer(const Duration(minutes: 5), () {
      if (!_autoHelpSent) {
        _sendAutoHelp();
      }
    });

    // Her 2 saniyede uygulamayı öne getir
    _focusTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      _bringToFront();
    });

    // Titreşim - Timer ile kontrol et (uygulama kapanınca durması için)
    bool? hasVibrator = await Vibration.hasVibrator();
    if (hasVibrator == true) {
      // İlk titreşim
      Vibration.vibrate(duration: 500);
      // Timer ile tekrarla
      _vibrationTimer = Timer.periodic(const Duration(milliseconds: 1000), (
        timer,
      ) {
        Vibration.vibrate(duration: 500);
      });
    }
  }

  void _sendAutoHelp() {
    if (_autoHelpSent) return;
    _autoHelpSent = true;

    // Alarmı durdur ve yardım ekranına git
    _vibrationTimer?.cancel();
    _autoHelpTimer?.cancel();
    _volumeTimer?.cancel();
    _focusTimer?.cancel();
    _audioPlayer.stop();
    Vibration.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    NotificationService().cancelAlertNotification();
    NavigationService.closeAlert();

    // Yardım formuna yönlendir (otomatik gönderim için flag ile)
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => const HelpFormScreen(autoSend: true),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _volumeTimer?.cancel();
    _focusTimer?.cancel();
    _vibrationTimer?.cancel();
    _autoHelpTimer?.cancel();
    // Sistem navigasyonunu geri aç
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _pulseController.dispose();
    _audioPlayer.stop();
    _audioPlayer.dispose();
    Vibration.cancel();
    if (_isFlashOn) {
      TorchLight.disableTorch();
    }
    super.dispose();
  }

  void _closeAlert() {
    _autoHelpTimer?.cancel();
    _vibrationTimer?.cancel();
    _audioPlayer.stop();
    Vibration.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    NotificationService().cancelAlertNotification();
    NavigationService.closeAlert();
    Navigator.pop(context);
  }

  void _notSafe() {
    _autoHelpTimer?.cancel();
    _vibrationTimer?.cancel();
    _audioPlayer.stop();
    Vibration.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    NotificationService().cancelAlertNotification();
    NavigationService.closeAlert();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const HelpFormScreen()),
    );
  }

  void _toggleWhistle() {
    setState(() {
      _isWhistleOn = !_isWhistleOn;
    });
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
    } catch (e) {
      // Flash error
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFFE53935),
        body: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),

              Pulse(
                infinite: true,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                    border: Border.all(color: Colors.white, width: 6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.4),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 100,
                      height: 90,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD54F),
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

              FadeInDown(
                child: Text(
                  "BALIKESIR'DE 3.5",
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

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 60),
                child: SlideInUp(
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _closeAlert,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4CAF50),
                        foregroundColor: Colors.white,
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

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 60),
                child: SlideInUp(
                  delay: const Duration(milliseconds: 100),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _notSafe,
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

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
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
                            : Colors.white.withValues(alpha: 0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.sports_score,
                        size: 36,
                        color: _isWhistleOn
                            ? Colors.white
                            : const Color(0xFFE53935),
                      ),
                    ),
                  ),

                  const SizedBox(width: 30),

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
                            : Colors.white.withValues(alpha: 0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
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
