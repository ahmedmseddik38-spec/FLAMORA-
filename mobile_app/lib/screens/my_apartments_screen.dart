import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import 'apartment_details_screen.dart';

class MyApartmentsScreen extends StatelessWidget {
  const MyApartmentsScreen({super.key});

  Future<void> _showApartmentDialog(BuildContext context, {ApartmentModel? existing}) async {
    final l = AppLocalizations.of(context);
    final state = context.read<AppState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final bldCtrl = TextEditingController(text: existing?.buildingName ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final cityCtrl = TextEditingController(text: existing?.city ?? '');
    final numCtrl = TextEditingController(text: existing?.apartmentNumber ?? '');
    final floorCtrl = TextEditingController(text: existing?.floorNumber ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.navyCard,
        title: Text(existing == null ? l.t('add_apartment') : l.t('edit_apartment')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: l.t('apartment_name'))),
              const SizedBox(height: 8),
              TextField(controller: bldCtrl, decoration: InputDecoration(labelText: l.t('building_name'))),
              const SizedBox(height: 8),
              TextField(controller: addrCtrl, decoration: InputDecoration(labelText: l.t('address'))),
              const SizedBox(height: 8),
              TextField(controller: cityCtrl, decoration: InputDecoration(labelText: l.t('city'))),
              const SizedBox(height: 8),
              TextField(controller: numCtrl, decoration: InputDecoration(labelText: l.t('apartment_number'))),
              const SizedBox(height: 8),
              TextField(controller: floorCtrl, decoration: InputDecoration(labelText: l.t('floor_number'))),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          ElevatedButton(
            onPressed: () async {
              final payload = {
                'name': nameCtrl.text.trim(),
                'building_name': bldCtrl.text.trim(),
                'address': addrCtrl.text.trim(),
                'city': cityCtrl.text.trim(),
                'apartment_number': numCtrl.text.trim(),
                'floor_number': floorCtrl.text.trim(),
              };
              if (existing == null) {
                await state.api.createApartment(payload);
              } else {
                await state.api.updateApartment(existing.id, payload);
              }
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

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l.t('my_apartments'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                onPressed: () => _showApartmentDialog(context),
                icon: const Icon(Icons.add),
                label: Text(l.t('add_apartment')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...state.apartments.map((apt) {
            final roomCount = apt.rooms.length;
            final sensorCount = state.sensors.where((s) => s.apartmentId == apt.id).length;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const Icon(Icons.apartment_rounded, color: AppTheme.infoBlue, size: 32),
                title: Text(apt.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${apt.buildingName} • ${apt.city} • #$roomCount rooms • $sensorCount sensors'),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'edit') {
                      await _showApartmentDialog(context, existing: apt);
                    } else if (v == 'delete') {
                      await state.api.deleteApartment(apt.id);
                      await state.refreshAll();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'edit', child: Text(l.t('edit_apartment'))),
                    PopupMenuItem(value: 'delete', child: Text(l.t('delete_apartment'))),
                  ],
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ApartmentDetailsScreen(apartmentId: apt.id)),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
