import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';

class HomeDashboardScreen extends StatelessWidget {
  const HomeDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();
    final robotStatus = state.robots.isNotEmpty ? state.robots.first.operationalStatus : 'OFFLINE';

    return RefreshIndicator(
      onRefresh: () => state.refreshAll(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (state.simulationActive) const DemoModeBanner(),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.35,
            children: [
              StatCard(
                title: l.t('total_apartments'),
                value: '${state.apartments.length}',
                icon: Icons.apartment,
                color: AppTheme.infoBlue,
              ),
              StatCard(
                title: l.t('connected_sensors'),
                value: '${state.connectedSensorsCount}',
                icon: Icons.sensors,
                color: AppTheme.normalGreen,
              ),
              StatCard(
                title: l.t('offline_sensors'),
                value: '${state.offlineSensorsCount}',
                icon: Icons.sensors_off,
                color: AppTheme.warningAmber,
              ),
              StatCard(
                title: l.t('active_fires'),
                value: '${state.activeEvents.length}',
                icon: Icons.local_fire_department,
                color: state.activeEvents.isNotEmpty ? AppTheme.fireRed : AppTheme.normalGreen,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.smart_toy_rounded, color: AppTheme.infoBlue),
              title: Text(l.t('robot_status')),
              subtitle: Text(state.robots.isNotEmpty ? state.robots.first.deviceCode : '-'),
              trailing: StatusBadge(label: robotStatus),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.t('recent_notifications'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (state.notifications.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('—', textAlign: TextAlign.center),
              ),
            )
          else
            ...state.notifications.take(5).map((n) {
              final title = l.isArabic ? n.titleAr : n.titleEn;
              final body = l.isArabic ? n.bodyAr : n.bodyEn;
              return Card(
                child: ListTile(
                  leading: Icon(
                    Icons.notifications_active_outlined,
                    color: statusColor(n.severity),
                  ),
                  title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: n.isSimulated
                      ? const StatusBadge(label: 'DEMO')
                      : StatusBadge(label: n.severity),
                ),
              );
            }),
        ],
      ),
    );
  }
}
