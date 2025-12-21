import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/guide_step_card.dart';

/// Water and Food management guide screen with survival steps
/// Figma node: 192:262
class WaterFoodGuideScreen extends StatelessWidget {
  const WaterFoodGuideScreen({super.key});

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
                    'Su ve Gıda Yönetimi',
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

                    // Step 1 - Su Kaynaklarını Belirle
                    const GuideStepCard(
                      stepNumber: 'ADIM 1',
                      title: 'Su Kaynaklarını Belirle',
                      description:
                          'Şebeke suyu güvenli değilse, şişelenmiş su, yağmur suyu veya doğal su kaynaklarını tespit edin. Su termosifi veya sıcak su deposundaki suyu kullanabilirsiniz.',
                      imagePath: 'assets/images/guide/su1.png',
                    ),

                    // Step 2 - Suyu Arıtma Yöntemleri
                    const GuideStepCard(
                      stepNumber: 'ADIM 2',
                      title: 'Suyu Arıtma Yöntemleri',
                      description:
                          'Suyu en az 1 dakika kaynatın. Kaynatma mümkün değilse, litre başına 2 damla çamaşır suyu ekleyip 30 dakika bekletin. Su arıtma tabletleri de kullanabilirsiniz.',
                      imagePath: 'assets/images/guide/su2.png',
                    ),

                    // Step 3 - Gıda Stoklama
                    const GuideStepCard(
                      stepNumber: 'ADIM 3',
                      title: 'Gıda Stoklama',
                      description:
                          'Bozulmayan gıdaları (konserve, kuruyemiş, bisküvi) öncelikli tüketin. Dondurulmuş gıdaları ilk 24-48 saatte kullanın. Açılan gıdaları serin ve kuru yerde saklayın.',
                      imagePath: 'assets/images/guide/su3.png',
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
