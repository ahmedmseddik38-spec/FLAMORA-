import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';

class EmergencyCenterScreen extends StatefulWidget {
  const EmergencyCenterScreen({super.key});

  @override
  State<EmergencyCenterScreen> createState() => _EmergencyCenterScreenState();
}

class _EmergencyCenterScreenState extends State<EmergencyCenterScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _formatRemaining(DateTime? dueAt) {
    if (dueAt == null) return '00:00';
    final nowUtc = DateTime.now().toUtc();
    final targetUtc = DateTime.utc(
      dueAt.year,
      dueAt.month,
      dueAt.day,
      dueAt.hour,
      dueAt.minute,
      dueAt.second,
    );
    final diff = targetUtc.difference(nowUtc).inSeconds;
    if (diff <= 0) return '00:00';
    final mins = (diff ~/ 60).toString().padLeft(2, '0');
    final secs = (diff % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();
    final active = state.activeEvents;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (state.simulationActive) const DemoModeBanner(),
        Text(l.t('emergency_center'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (active.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.verified_user_outlined, color: AppTheme.normalGreen, size: 48),
                  const SizedBox(height: 8),
                  Text(l.t('no_active_emergency'), textAlign: TextAlign.center),
                ],
              ),
            ),
          )
        else
          ...active.map((ev) {
            final apt = state.apartments.where((a) => a.id == ev.apartmentId).firstOrNull;
            final room = apt?.rooms.where((r) => r.id == ev.roomId).firstOrNull;
            final robot = state.robots.where((r) => r.apartmentId == ev.apartmentId).firstOrNull;
            final isEscalated = ev.status == 'ESCALATED';

            return Card(
              color: AppTheme.fireRed.withOpacity(0.14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppTheme.fireRed, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.local_fire_department, color: AppTheme.fireRed, size: 28),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${apt?.name ?? ev.apartmentId} — ${room?.name ?? ev.roomId ?? "Room"}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                        StatusBadge(label: ev.status),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('Event: ${ev.eventCode} • ${ev.triggerReason}'),
                    Text('Detected: ${ev.detectedAt.toLocal().toString().split(".").first}'),
                    Text(
                      'Smoke: ${ev.smokeAtTrigger?.toStringAsFixed(1) ?? "-"} | '
                      'Temp: ${ev.tempAtTrigger?.toStringAsFixed(1) ?? "-"} °C | '
                      'CO: ${ev.coAtTrigger?.toStringAsFixed(1) ?? "-"} ppm',
                    ),
                    Text('${l.t('robot_status')}: ${robot?.operationalStatus ?? "OFFLINE"}'),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.navyBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(isEscalated ? l.t('escalated_status') : l.t('escalation_countdown')),
                          Text(
                            isEscalated ? 'ESCALATED' : _formatRemaining(ev.escalationDueAt),
                            style: const TextStyle(
                                color: AppTheme.fireRed, fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.normalGreen),
                        onPressed: () async {
                          await state.stopAlarmSoundOnly();
                          if (!state.isOfflineDemoSession) {
                            await state.api.resolveEvent(ev.id, 'Confirmed resolved by owner');
                            await state.refreshAll();
                          } else {
                            await state.resetTestAlerts();
                          }
                        },
                        child: Text(l.t('mark_resolved')),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        Text(l.t('emergency_contacts'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...state.contacts.map((c) => Card(
              child: ListTile(
                leading: const Icon(Icons.contact_phone_outlined, color: AppTheme.warningAmber),
                title: Text(c.name),
                subtitle: Text('${c.relationship} • ${c.phone}'),
                trailing: Text('#${c.priority}'),
              ),
            )),
        const SizedBox(height: 16),
        Text(l.t('event_history'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...state.events.map((ev) => Card(
              child: ListTile(
                title: Text(ev.eventCode),
                subtitle: Text('${ev.triggerReason} • ${ev.detectedAt.toLocal().toString().split(".").first}'),
                trailing: StatusBadge(label: ev.status),
              ),
            )),
      ],
    );
  }
}
