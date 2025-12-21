import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/guide_step_card.dart';
import 'cpr_guide_screen.dart';
import 'first_aid_guide_screen.dart';
import 'earthquake_guide_screen.dart';
import 'water_food_guide_screen.dart';

/// Main offline guide selection screen
/// Figma node: 172:418
class OfflineGuideScreen extends StatelessWidget {
  const OfflineGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [const Color(0xFF1E3A8A), const Color(0xFF172554)],
          ),
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 50,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header with back button
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.arrow_back,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      'Offline Rehber',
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
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 24),

                      // Acil Durum Section
                      Text(
                        'Acil Durum',
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // İlk Yardım Card
                      GuideTopicCard(
                        title: 'İlk Yardım',
                        description:
                            'Temel ilk yardım bilgileri ve acil müdahale yöntemleri',
                        icon: Icons.local_hospital,
                        iconBackgroundColor: const Color(0xFFFEF2F2),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const FirstAidGuideScreen(),
                            ),
                          );
                        },
                      ),

                      // Su/Gıda Yönetimi Card
                      GuideTopicCard(
                        title: 'Su/Gıda Yönetimi',
                        description:
                            'Afet sonrası su ve besin kaynaklarının yönetimi',
                        icon: Icons.water_drop,
                        iconBackgroundColor: const Color(0xFFFEF2F2),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const WaterFoodGuideScreen(),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 24),

                      // Güvenlik Section
                      Text(
                        'Güvenlik',
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Deprem Anında Card
                      GuideTopicCard(
                        title: 'Deprem Anında',
                        description:
                            'Deprem anında ve sonrasında yapılması gerekenler',
                        icon: Icons.warning_amber_rounded,
                        iconBackgroundColor: const Color(0xFFFEF2F2),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const EarthquakeGuideScreen(),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 24),

                      // Hayat Kurtarma Section
                      Text(
                        'Hayat Kurtarma',
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Temel Hayat Desteği Card
                      GuideTopicCard(
                        title: 'Temel Hayat Desteği',
                        description: 'CPR ve temel hayat kurtarma teknikleri',
                        icon: Icons.favorite,
                        iconBackgroundColor: const Color(0xFFFEF2F2),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const CprGuideScreen(),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
