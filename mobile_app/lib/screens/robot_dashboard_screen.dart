import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';

class RobotDashboardScreen extends StatefulWidget {
  const RobotDashboardScreen({super.key});

  @override
  State<RobotDashboardScreen> createState() => _RobotDashboardScreenState();
}

class _RobotDashboardScreenState extends State<RobotDashboardScreen> {
  late final TextEditingController _lengthCtrl;
  late final TextEditingController _widthCtrl;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _lengthCtrl = TextEditingController(text: state.apartmentLengthM.toStringAsFixed(1));
    _widthCtrl = TextEditingController(text: state.apartmentWidthM.toStringAsFixed(1));
  }

  @override
  void dispose() {
    _lengthCtrl.dispose();
    _widthCtrl.dispose();
    super.dispose();
  }

  static const List<String> _stages = [
    'COMMAND_RECEIVED',
    'ROBOT_ACTIVATED',
    'MOVING',
    'ARRIVED',
    'EXTINGUISHING',
    'COMPLETED',
  ];

  Future<void> _registerRobotDialog(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final state = context.read<AppState>();
    if (state.apartments.isEmpty) return;

    String selectedApt = state.apartments.first.id;
    final codeCtrl = TextEditingController(text: 'ROBOT_001');
    final ipCtrl = TextEditingController(text: '192.168.1.50');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.navyCard,
        title: Text(l.t('register_robot')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: selectedApt,
              items: state.apartments
                  .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                  .toList(),
              onChanged: (v) => selectedApt = v!,
            ),
            const SizedBox(height: 8),
            TextField(controller: codeCtrl, decoration: InputDecoration(labelText: l.t('device_id'))),
            const SizedBox(height: 8),
            TextField(controller: ipCtrl, decoration: const InputDecoration(labelText: 'Robot LAN IP')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          ElevatedButton(
            onPressed: () async {
              final res = await state.api.registerRobot({
                'apartment_id': selectedApt,
                'device_code': codeCtrl.text.trim(),
                'local_ip': ipCtrl.text.trim(),
              });
              await state.refreshAll();
              if (ctx.mounted) {
                Navigator.pop(ctx);
                showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    backgroundColor: AppTheme.navyCard,
                    title: const Text('Robot Provisioned Credentials'),
                    content: SelectableText(
                      'Apartment ID: ${res['robot']['apartment_id']}\n'
                      'MQTT User: ${res['mqtt_username']}\n'
                      'MQTT Pass: ${res['mqtt_password']}\n'
                      'HMAC Secret: ${res['hmac_secret']}\n\n'
                      'Copy these into firmware/robot_interface_esp32/include/config.h.',
                    ),
                  ),
                );
              }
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (state.simulationActive) const DemoModeBanner(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l.t('robot_dashboard'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: state.apartments.isEmpty ? null : () => _registerRobotDialog(context),
              icon: const Icon(Icons.add),
              label: Text(l.t('register_robot')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.infoBlue.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.security, color: AppTheme.infoBlue, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l.t('robot_safety_note'),
                    style: const TextStyle(color: AppTheme.infoBlue, fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.straighten_rounded, color: AppTheme.warningAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.t('apartment_dimensions'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _lengthCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: l.t('length_m')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _widthCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: l.t('width_m')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${l.t('area_sqm')}: ${state.apartmentAreaSqM.toStringAsFixed(1)} m²',
                      style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 13),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        final len = double.tryParse(_lengthCtrl.text.trim()) ?? state.apartmentLengthM;
                        final wid = double.tryParse(_widthCtrl.text.trim()) ?? state.apartmentWidthM;
                        await state.saveApartmentDimensions(len, wid);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.t('dimensions_saved'))),
                          );
                        }
                      },
                      child: Text(l.t('save_dimensions')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...state.robots.map((robot) {
          final currentIdx = _stages.indexOf(robot.operationalStatus);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.smart_toy_rounded, color: AppTheme.infoBlue),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(robot.deviceCode,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      StatusBadge(label: robot.connectionStatus),
                      const SizedBox(width: 6),
                      StatusBadge(label: robot.operationalStatus),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('${l.t('current_task')}: ${robot.currentTask ?? "-"}'),
                  Text('${l.t('current_event')}: ${robot.currentEventId ?? "-"}'),
                  Text('${l.t('last_comm')}: ${robot.lastCommunicationAt?.toLocal().toString().split(".").first ?? "-"}',
                      style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 12)),
                  const SizedBox(height: 14),
                  ...List.generate(_stages.length, (i) {
                    final done = currentIdx >= i;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(
                            done ? Icons.check_circle : Icons.radio_button_unchecked,
                            size: 18,
                            color: done ? AppTheme.normalGreen : AppTheme.mutedSlate,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _stages[i],
                            style: TextStyle(
                              color: done ? Colors.white : AppTheme.mutedSlate,
                              fontWeight: done ? FontWeight.w600 : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
