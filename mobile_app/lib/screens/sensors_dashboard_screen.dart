import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';

class SensorsDashboardScreen extends StatelessWidget {
  const SensorsDashboardScreen({super.key});

  Future<void> _addSensorDialog(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final state = context.read<AppState>();
    if (state.apartments.isEmpty) return;

    String selectedApt = state.apartments.first.id;
    String? selectedRoom =
        state.apartments.first.rooms.isNotEmpty ? state.apartments.first.rooms.first.id : null;
    final codeCtrl = TextEditingController(text: 'SENSOR_001');
    final modelCtrl = TextEditingController(text: 'GENERIC_ESP32_MULTI');
    bool supportsCo = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final apt = state.apartments.firstWhere((a) => a.id == selectedApt);
          return AlertDialog(
            backgroundColor: AppTheme.navyCard,
            title: Text(l.t('add_sensor')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: selectedApt,
                    items: state.apartments
                        .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() {
                      selectedApt = v!;
                      final a = state.apartments.firstWhere((x) => x.id == selectedApt);
                      selectedRoom = a.rooms.isNotEmpty ? a.rooms.first.id : null;
                    }),
                  ),
                  const SizedBox(height: 8),
                  if (apt.rooms.isNotEmpty)
                    DropdownButtonFormField<String>(
                      value: selectedRoom,
                      items: apt.rooms
                          .map((r) => DropdownMenuItem(value: r.id, child: Text('${r.name} (${r.roomCode})')))
                          .toList(),
                      onChanged: (v) => setLocal(() => selectedRoom = v),
                    ),
                  const SizedBox(height: 8),
                  TextField(controller: codeCtrl, decoration: InputDecoration(labelText: l.t('device_id'))),
                  const SizedBox(height: 8),
                  TextField(controller: modelCtrl, decoration: InputDecoration(labelText: l.t('hardware_model'))),
                  SwitchListTile(
                    title: Text(l.t('supports_co')),
                    value: supportsCo,
                    onChanged: (v) => setLocal(() => supportsCo = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final res = await state.api.registerSensor({
                    'apartment_id': selectedApt,
                    'room_id': selectedRoom,
                    'device_code': codeCtrl.text.trim(),
                    'hardware_model': modelCtrl.text.trim(),
                    'supports_co': supportsCo,
                  });
                  await state.refreshAll();
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        backgroundColor: AppTheme.navyCard,
                        title: const Text('ESP32 Provisioned Credentials'),
                        content: SelectableText(
                          'Apartment ID: ${res['sensor']['apartment_id']}\n'
                          'Room ID: ${res['sensor']['room_id'] ?? ''}\n'
                          'MQTT User: ${res['mqtt_username']}\n'
                          'MQTT Pass: ${res['mqtt_password']}\n'
                          'HMAC Secret: ${res['hmac_secret']}\n\n'
                          'Copy these into firmware/sensor_esp32/include/config.h.',
                        ),
                      ),
                    );
                  }
                },
                child: Text(l.t('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (state.simulationActive) const DemoModeBanner(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l.t('sensors_dashboard'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: state.apartments.isEmpty ? null : () => _addSensorDialog(context),
              icon: const Icon(Icons.add),
              label: Text(l.t('add_sensor')),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...state.sensors.map((s) {
          final apt = state.apartments.where((a) => a.id == s.apartmentId).firstOrNull;
          final room = apt?.rooms.where((r) => r.id == s.roomId).firstOrNull;
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('${s.deviceCode} • ${room?.name ?? "-"}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      StatusBadge(label: s.connectionStatus),
                      const SizedBox(width: 6),
                      StatusBadge(label: s.detectionStatus),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: AppTheme.mutedSlate),
                        onPressed: () async {
                          await state.api.deleteSensor(s.id);
                          await state.refreshAll();
                        },
                      ),
                    ],
                  ),
                  Text('${apt?.name ?? "-"} • ${s.hardwareModel}',
                      style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 12)),
                  const Divider(height: 20),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text('${l.t('smoke_reading')}: ${s.lastSmokeReading?.toStringAsFixed(1) ?? "-"}'),
                      Text('${l.t('temp_reading')}: ${s.lastTempReading?.toStringAsFixed(1) ?? "-"} °C'),
                      if (s.supportsCo)
                        Text('${l.t('co_reading')}: ${s.lastCoReading?.toStringAsFixed(1) ?? "-"} ppm'),
                      Text('${l.t('last_comm')}: ${s.lastCommunicationAt?.toLocal().toString().split(".").first ?? "-"}'),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
