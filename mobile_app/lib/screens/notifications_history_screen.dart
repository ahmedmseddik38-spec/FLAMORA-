import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';

class NotificationsHistoryScreen extends StatelessWidget {
  const NotificationsHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('notifications_history')),
        actions: [
          TextButton(
            onPressed: () async {
              await state.api.markAllNotificationsRead();
              await state.refreshAll();
            },
            child: Text(l.t('mark_all_read')),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: state.notifications.length,
        itemBuilder: (_, i) {
          final n = state.notifications[i];
          final title = l.isArabic ? n.titleAr : n.titleEn;
          final body = l.isArabic ? n.bodyAr : n.bodyEn;
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Icon(Icons.notifications, color: statusColor(n.severity)),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(body),
                  const SizedBox(height: 4),
                  Text(n.createdAt.toLocal().toString().split('.').first,
                      style: const TextStyle(fontSize: 11)),
                ],
              ),
              trailing: StatusBadge(label: n.isSimulated ? 'DEMO' : n.severity),
            ),
          );
        },
      ),
    );
  }
}
