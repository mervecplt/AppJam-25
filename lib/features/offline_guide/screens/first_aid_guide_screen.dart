import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/guide_step_card.dart';

/// First Aid guide screen with injury care topics
/// Figma node: 192:257
class FirstAidGuideScreen extends StatelessWidget {
  const FirstAidGuideScreen({super.key});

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
                    'İlk Yardım',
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

                    // Topic 1 - Kemik Kırığı Tespiti
                    const GuideStepCard(
                      stepNumber: 'KONU 1',
                      title: 'Kemik Kırığı Tespiti',
                      description:
                          'Şiddetli ağrı, şişlik, morarma, hareket kısıtlılığı ve deformite belirtileriyle kemik kırığını tespit edin. Kırık bölgeyi hareket ettirmeyin ve sabitleyin.',
                      imagePath: 'assets/images/guide/ağır1.png',
                      showArrow: true,
                    ),

                    // Topic 2 - Turnike Kullanımı
                    const GuideStepCard(
                      stepNumber: 'KONU 2',
                      title: 'Turnike Kullanımı',
                      description:
                          'Ciddi kanama durumunda, yaranın üst kısmına (kalbe yakın) turnike uygulayın. Turnike zamanını mutlaka not edin ve profesyonel yardım gelene kadar gevşetmeyin.',
                      imagePath: 'assets/images/guide/turnike.jpg',
                      showArrow: true,
                    ),

                    // Topic 3 - Ağır Kanama Kontrolü
                    const GuideStepCard(
                      stepNumber: 'KONU 3',
                      title: 'Ağır Kanama Kontrolü',
                      description:
                          'Temiz bir bezle yaraya doğrudan baskı uygulayın. Kanama durmazsa ek bez ekleyin ancak ilkini kaldırmayın. Kanamalı bölgeyi kalp seviyesinin üstünde tutun.',
                      imagePath: 'assets/images/guide/elavation.jpg',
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
