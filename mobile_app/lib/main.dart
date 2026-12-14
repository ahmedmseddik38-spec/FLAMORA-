import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/l10n/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'providers/app_state.dart';
import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Runs without Firebase when google-services.json is not yet configured.
  }
  final appState = AppState();
  runApp(
    ChangeNotifierProvider.value(
      value: appState,
      child: const FlamoraApp(),
    ),
  );
  await appState.initialize();
}

class FlamoraApp extends StatelessWidget {
  const FlamoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    Widget home;
    if (!state.isInitialized) {
      home = const SplashScreen();
    } else if (!state.onboardingSeen) {
      home = const OnboardingScreen();
    } else if (!state.isAuthenticated) {
      home = const AuthScreen();
    } else {
      home = const MainShell();
    }

    return MaterialApp(
      title: 'FLAMORA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      locale: state.locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );
  }
}
