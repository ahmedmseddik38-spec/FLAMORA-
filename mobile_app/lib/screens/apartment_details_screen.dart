import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';
import 'floor_plan_viewer_screen.dart';

class ApartmentDetailsScreen extends StatelessWidget {
  final String apartmentId;
  const ApartmentDetailsScreen({super.key, required this.apartmentId});

  Future<void> _uploadPdf(BuildContext context) async {
    final state = context.read<AppState>();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;
    await state.uploadFloorPlan(apartmentId, file.name, file.bytes!);
  }

  Future<void> _addRoomDialog(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final state = context.read<AppState>();
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.navyCard,
        title: Text(l.t('add_room')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: codeCtrl, decoration: InputDecoration(labelText: l.t('room_code'))),
            const SizedBox(height: 8),
            TextField(controller: nameCtrl, decoration: InputDecoration(labelText: l.t('room_name'))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          ElevatedButton(
            onPressed: () async {
              await state.api.createRoom(apartmentId, {
                'room_code': codeCtrl.text.trim(),
                'name': nameCtrl.text.trim(),
              });
              await state.refreshAll();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(l.t('save')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();
    final apt = state.apartments.where((a) => a.id == apartmentId).firstOrNull;
    if (apt == null) return const Scaffold(body: Center(child: Text('Not found')));

    final aptSensors = state.sensors.where((s) => s.apartmentId == apt.id).toList();
    final robot = state.robots.where((r) => r.apartmentId == apt.id).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(apt.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${apt.buildingName} — ${apt.city}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('${apt.address} • #${apt.apartmentNumber} (Floor ${apt.floorNumber})',
                      style: const TextStyle(color: AppTheme.mutedSlate)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('${l.t('robot_status')}: '),
                      StatusBadge(label: robot?.operationalStatus ?? 'OFFLINE'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.t('floor_plan_viewer'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(apt.floorPlan != null ? apt.floorPlan!.fileName : l.t('no_floor_plan'),
                      style: const TextStyle(color: AppTheme.mutedSlate)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _uploadPdf(context),
                        icon: const Icon(Icons.upload_file),
                        label: Text(l.t('upload_pdf')),
                      ),
                      if (apt.floorPlan != null)
                        ElevatedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FloorPlanViewerScreen(apartmentId: apt.id),
                            ),
                          ),
                          icon: const Icon(Icons.map_outlined),
                          label: Text(l.t('view_floor_plan')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l.t('registered_rooms'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              TextButton.icon(
                onPressed: () => _addRoomDialog(context),
                icon: const Icon(Icons.add),
                label: Text(l.t('add_room')),
              ),
            ],
          ),
          ...apt.rooms.map((room) {
            final roomSensors = aptSensors.where((s) => s.roomId == room.id).toList();
            return Card(
              child: ListTile(
                title: Text('${room.name} (${room.roomCode})'),
                subtitle: Text(
                  roomSensors.isEmpty
                      ? 'No sensor assigned'
                      : roomSensors.map((s) => '${s.deviceCode}: ${s.detectionStatus}').join(', '),
                ),
                trailing: roomSensors.isNotEmpty
                    ? StatusBadge(label: roomSensors.first.detectionStatus)
                    : null,
              ),
            );
          }),
        ],
      ),
    );
  }
}
