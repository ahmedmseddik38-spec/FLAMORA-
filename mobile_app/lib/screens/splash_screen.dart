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
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppTheme.fireRed.withOpacity(0.16),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.fireRed, width: 2),
                ),
                child: const Icon(Icons.local_fire_department_rounded, color: AppTheme.fireRed, size: 52),
              ),
              const SizedBox(height: 20),
              Text(
                l.t('app_name'),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 1.5),
              ),
              const SizedBox(height: 8),
              Text(
                l.t('tagline'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 14),
              ),
              const SizedBox(height: 32),
              if (!state.isInitialized) const CircularProgressIndicator(color: AppTheme.fireRed),
            ],
          ),
        ),
      ),
    );
  }
}
