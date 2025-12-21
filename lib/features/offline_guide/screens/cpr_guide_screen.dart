import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/guide_step_card.dart';

/// CPR (Kalp Masajı) guide screen with step-by-step instructions
/// Figma node: 192:202
class CprGuideScreen extends StatelessWidget {
  const CprGuideScreen({super.key});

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
                    'Kalp Masajı (CPR)',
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

                    // Step 1
                    const GuideStepCard(
                      stepNumber: 'ADIM 1',
                      title: 'Güvenilir Ortam Kontrolü',
                      description:
                          'Öncelikle kendinizin ve çevrenizin güvende olduğundan emin olun. Tehlikeli maddeleri, elektrik kaynaklarını ve trafik gibi riskleri kontrol edin.',
                      imagePath: 'assets/images/guide/cpr1.png',
                    ),

                    // Step 2
                    const GuideStepCard(
                      stepNumber: 'ADIM 2',
                      title: 'Bilinç Kontrolü',
                      description:
                          'Kişinin omuzlarına hafifçe dokunup "İyi misiniz?" diye sorun. Yanıt yoksa, göğüs hareketini ve nefes alıp almadığını kontrol edin.',
                      imagePath: 'assets/images/guide/cpr2.png',
                    ),

                    // Step 3
                    const GuideStepCard(
                      stepNumber: 'ADIM 3',
                      title: '112\'yi Ara',
                      description:
                          'Hemen 112\'yi arayın veya birinden aramasını isteyin. Otomatik eksternal defibrilatör (AED) varsa getirmesini söyleyin.',
                      imagePath: 'assets/images/guide/cpr3.png',
                    ),

                    // Step 4
                    const GuideStepCard(
                      stepNumber: 'ADIM 4',
                      title: 'CPR\'a Başla',
                      description:
                          'Kişiyi sert bir zemine sırt üstü yatırın. Göğüs kemiğinin ortasına, iki elinizi üst üste koyarak 5-6 cm derinliğinde ve dakikada 100-120 baskı hızında göğüs kompresyonu uygulayın.',
                      imagePath: 'assets/images/guide/cpr4.png',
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
