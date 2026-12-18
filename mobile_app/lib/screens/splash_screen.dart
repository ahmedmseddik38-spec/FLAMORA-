import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset(
                  'assets/images/flamora_logo.png',
                  width: 140,
                  height: 140,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                l.t('app_name'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  color: AppTheme.ivoryText,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l.t('tagline'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 14),
              ),
              const SizedBox(height: 32),
              if (!state.isInitialized)
                const CircularProgressIndicator(color: AppTheme.ivoryText),
            ],
          ),
        ),
      ),
    );
  }
}
