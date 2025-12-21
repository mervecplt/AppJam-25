import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/guide_step_card.dart';

/// Earthquake safety guide screen with survival topics
/// Figma node: 192:259
class EarthquakeGuideScreen extends StatelessWidget {
  const EarthquakeGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E3A8A),
      body: SafeArea(
        child: Column(
          children: [
            // Header with back button
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              color: const Color(0xFF1E3A8A),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Text(
                      '←',
                      style: GoogleFonts.inter(
                        fontSize: 24,
                        fontWeight: FontWeight.w400,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 15),
                  Text(
                    'Deprem Güvenliği',
                    style: GoogleFonts.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    const SizedBox(height: 10),

                    // Topic 1 - Güvenli Köşe Koruması
                    const GuideStepCard(
                      stepNumber: 'KONU 1',
                      title: 'Güvenli Köşe Koruması',
                      description:
                          'ÇÖK-KAPAN-TUTUN: Deprem anında hemen yere çökün, sağlam bir masa veya mobilyanın altına girin, başınızı ve boynunuzu koruyun. Sarsıntı bitene kadar bekleyin.',
                      imagePath: 'assets/images/guide/enkaz1.png',
                      showArrow: true,
                    ),

                    // Topic 2 - Yıkıntı Altından Kurtulma
                    const GuideStepCard(
                      stepNumber: 'KONU 2',
                      title: 'Yıkıntı Altından Kurtulma',
                      description:
                          'Sakin kalın ve enerjinizi koruyun. Hareket edebiliyorsanız, kaynaklara (ışık, hava) doğru ilerleyin. Boru veya duvara vurarak ses çıkarın, bağırmak son çare olmalı.',
                      imagePath: 'assets/images/guide/enkaz2.png',
                      showArrow: true,
                    ),

                    // Topic 3 - Enkaz Altında Davranış
                    const GuideStepCard(
                      stepNumber: 'KONU 3',
                      title: 'Enkaz Altında Davranış',
                      description:
                          'Ağzınızı ve burnunuzu bez ile kapatarak tozdan korunun. Açık alevden kaçının (gaz kaçağı olabilir). Düzenli aralıklarla ses çıkararak yardım ekiplerinin sizi bulmasını sağlayın.',
                      imagePath: 'assets/images/guide/enkaz3.png',
                      showArrow: true,
                    ),

                    const SizedBox(height: 20),

                    // Continue Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3B82F6),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          'Tamamla',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
