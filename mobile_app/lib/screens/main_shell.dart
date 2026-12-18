import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import 'emergency_center_screen.dart';
import 'home_dashboard_screen.dart';
import 'my_apartments_screen.dart';
import 'notifications_history_screen.dart';
import 'robot_dashboard_screen.dart';
import 'sensors_dashboard_screen.dart';
import 'settings_screen.dart';
import 'test_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();
    final hasEmergency = state.activeEvents.isNotEmpty;

    final screens = const [
      HomeDashboardScreen(),
      MyApartmentsScreen(),
      SensorsDashboardScreen(),
      RobotDashboardScreen(),
      EmergencyCenterScreen(),
      SettingsScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/images/flamora_logo.png', width: 28, height: 28),
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(l.t('app_name'), overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TestScreen()),
            ),
            icon: const Icon(Icons.science_rounded, color: AppTheme.warningAmber, size: 18),
            label: const Text('Test', style: TextStyle(color: AppTheme.ivoryText)),
          ),
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationsHistoryScreen()),
                ),
              ),
              if (state.unreadNotificationsCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: AppTheme.fireRed, shape: BoxShape.circle),
                    child: Text(
                      '${state.unreadNotificationsCount}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => state.refreshAll(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (hasEmergency)
            Material(
              color: AppTheme.fireRed,
              child: InkWell(
                onTap: () => setState(() => _index = 4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${l.t('active_fires')}: ${state.activeEvents.length}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(child: screens[_index]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppTheme.navySurface,
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: l.t('nav_home')),
          NavigationDestination(icon: const Icon(Icons.apartment_outlined), label: l.t('nav_apartments')),
          NavigationDestination(icon: const Icon(Icons.sensors_outlined), label: l.t('nav_sensors')),
          NavigationDestination(icon: const Icon(Icons.smart_toy_outlined), label: l.t('nav_robot')),
          NavigationDestination(
            icon: Icon(Icons.emergency_outlined, color: hasEmergency ? AppTheme.fireRed : null),
            label: l.t('nav_emergency'),
          ),
          NavigationDestination(icon: const Icon(Icons.settings_outlined), label: l.t('nav_settings')),
        ],
      ),
    );
  }
}
