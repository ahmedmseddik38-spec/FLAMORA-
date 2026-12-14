import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.read<AppState>();

    final slides = [
      (Icons.sensors_rounded, l.t('onb_1_title'), l.t('onb_1_desc'), AppTheme.infoBlue),
      (Icons.picture_as_pdf_rounded, l.t('onb_2_title'), l.t('onb_2_desc'), AppTheme.normalGreen),
      (Icons.smart_toy_rounded, l.t('onb_3_title'), l.t('onb_3_desc'), AppTheme.warningAmber),
      (Icons.notifications_active_rounded, l.t('onb_4_title'), l.t('onb_4_desc'), AppTheme.fireRed),
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(
            onPressed: () => state.setLanguage(l.isArabic ? 'en' : 'ar'),
            child: Text(l.isArabic ? 'EN' : 'عربي', style: const TextStyle(color: AppTheme.infoBlue)),
          ),
          TextButton(
            onPressed: () => state.completeOnboarding(),
            child: Text(l.t('skip'), style: const TextStyle(color: AppTheme.mutedSlate)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) {
                final (icon, title, desc, color) = slides[i];
                return Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 56, color: color),
                      ),
                      const SizedBox(height: 28),
                      Text(title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 14),
                      Text(desc,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 15, color: AppTheme.mutedSlate, height: 1.5)),
                    ],
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              slides.length,
              (i) => Container(
                width: _page == i ? 24 : 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: _page == i ? AppTheme.fireRed : AppTheme.navyBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  if (_page < slides.length - 1) {
                    _controller.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                  } else {
                    state.completeOnboarding();
                  }
                },
                child: Text(_page == slides.length - 1 ? l.t('get_started') : l.t('next')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
