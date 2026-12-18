import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import '../services/notification_service.dart';
import '../widgets/common_widgets.dart';

class TestScreen extends StatelessWidget {
  const TestScreen({super.key});

  Future<void> _ensurePermAndRun(BuildContext context, Future<void> Function() action) async {
    final l = AppLocalizations.of(context);
    await PushNotificationService.requestAndroidPermission();
    await action();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.brandCrimson,
          content: Text(l.t('test_done_snack'), style: const TextStyle(color: AppTheme.ivoryText)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();
    final sensorStatus =
        state.sensors.isNotEmpty ? state.sensors.first.detectionStatus : 'NORMAL';
    final robotStatus =
        state.robots.isNotEmpty ? state.robots.first.operationalStatus : 'IDLE';

    return Scaffold(
      appBar: AppBar(title: Text(l.t('test_screen_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const DemoModeBanner(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.science_rounded, color: AppTheme.warningAmber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l.t('test_screen_title'),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l.t('test_screen_desc'),
                    style: const TextStyle(color: AppTheme.mutedSlate, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.fireRed,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              ),
              onPressed: () => _ensurePermAndRun(context, () => state.triggerTestRoom1FireAlert()),
              icon: const Icon(Icons.local_fire_department_rounded, size: 26),
              label: Text(
                l.t('btn_test_fire_room1'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.brandCrimson,
                foregroundColor: AppTheme.ivoryText,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              ),
              onPressed: () =>
                  _ensurePermAndRun(context, () => state.triggerTestCivilDefenseAlert()),
              icon: const Icon(Icons.phone_in_talk_rounded, size: 24),
              label: Text(
                l.t('btn_test_civil_defense'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.ivoryText,
                side: const BorderSide(color: AppTheme.sageGrey),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              ),
              onPressed: () => _ensurePermAndRun(context, () => state.resetTestAlerts()),
              icon: const Icon(Icons.restart_alt_rounded),
              label: Text(l.t('btn_test_reset')),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Room 1 / SENSOR_001'),
                      StatusBadge(label: sensorStatus),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('ROBOT_001'),
                      StatusBadge(label: robotStatus),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l.t('active_fires')),
                      StatusBadge(label: '${state.activeEvents.length}'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
