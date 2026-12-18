import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import '../services/notification_service.dart';
import 'test_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _robotIpCtrl;
  late final TextEditingController _smsPhoneCtrl;

  @override
  void initState() {
    super.initState();
    final st = context.read<AppState>();
    _urlCtrl = TextEditingController(text: st.api.baseUrl);
    _robotIpCtrl = TextEditingController(text: st.robotLocalIp);
    _smsPhoneCtrl = TextEditingController(text: st.currentUser?.phone ?? '');
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _robotIpCtrl.dispose();
    _smsPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _addContactDialog(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final state = context.read<AppState>();
    final nameCtrl = TextEditingController();
    final relCtrl = TextEditingController(text: 'Family');
    final phoneCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.navyCard,
        title: Text(l.t('add_contact')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: InputDecoration(labelText: l.t('full_name'))),
            const SizedBox(height: 8),
            TextField(controller: relCtrl, decoration: const InputDecoration(labelText: 'Relationship')),
            const SizedBox(height: 8),
            TextField(controller: phoneCtrl, decoration: InputDecoration(labelText: l.t('phone'))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          ElevatedButton(
            onPressed: () async {
              await state.api.createContact({
                'name': nameCtrl.text.trim(),
                'relationship': relCtrl.text.trim(),
                'phone': phoneCtrl.text.trim(),
                'priority': 1,
                'notify_on_escalation': true,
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
    final user = state.currentUser;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l.t('settings'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (user != null)
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(user.fullName),
              subtitle: Text(user.email),
              trailing: TextButton(
                onPressed: () => state.logout(),
                child: Text(l.t('logout'), style: const TextStyle(color: AppTheme.fireRed)),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            title: Text(l.t('language')),
            trailing: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'ar', label: Text(l.t('arabic'))),
                ButtonSegment(value: 'en', label: Text(l.t('english'))),
              ],
              selected: {state.locale.languageCode},
              onSelectionChanged: (sel) => state.setLanguage(sel.first),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (user != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.t('notification_prefs'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  SwitchListTile(
                    title: Text(l.t('sound_alerts')),
                    value: user.soundEnabled,
                    onChanged: (v) => state.updateNotificationPrefs(soundEnabled: v),
                  ),
                  SwitchListTile(
                    title: Text(l.t('vibration')),
                    value: user.vibrationEnabled,
                    onChanged: (v) => state.updateNotificationPrefs(vibrationEnabled: v),
                  ),
                  SwitchListTile(
                    title: Text(l.t('critical_alerts')),
                    value: user.criticalAlertsEnabled,
                    onChanged: (v) => state.updateNotificationPrefs(criticalAlertsEnabled: v),
                  ),
                  SwitchListTile(
                    title: Text(l.t('sms_alerts')),
                    value: user.smsAlertsEnabled,
                    onChanged: (v) => state.updateNotificationPrefs(smsAlertsEnabled: v),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.t('sms_note'),
                            style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 12)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _smsPhoneCtrl,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(labelText: l.t('sms_phone_label')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () async {
                                await state.updateNotificationPrefs(phone: _smsPhoneCtrl.text.trim());
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(l.t('sms_saved'))),
                                  );
                                }
                              },
                              child: Text(l.t('save')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Text(l.t('android_perm_note'),
                        style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 12)),
                  ),
                  TextButton.icon(
                    onPressed: () => PushNotificationService.requestAndroidPermission(),
                    icon: const Icon(Icons.notifications_active),
                    label: Text(l.t('request_notif_perm')),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(l.t('emergency_contacts'),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    TextButton.icon(
                      onPressed: () => _addContactDialog(context),
                      icon: const Icon(Icons.add),
                      label: Text(l.t('add_contact')),
                    ),
                  ],
                ),
                ...state.contacts.map((c) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(c.name),
                      subtitle: Text('${c.relationship} • ${c.phone}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          await state.api.deleteContact(c.id);
                          await state.refreshAll();
                        },
                      ),
                    )),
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
                Text(l.t('simulation_controls'),
                    style: const TextStyle(color: AppTheme.warningAmber, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const TestScreen()),
                    ),
                    icon: const Icon(Icons.science_rounded),
                    label: Text(l.t('test_screen_title')),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => state.bootstrapSimulation(),
                      child: Text(l.t('sim_bootstrap')),
                    ),
                    OutlinedButton(
                      onPressed: () => state.triggerSimulation('WARNING_READING'),
                      child: Text(l.t('sim_warning')),
                    ),
                    ElevatedButton(
                      onPressed: () => state.triggerSimulation('CONFIRM_FIRE'),
                      child: Text(l.t('sim_confirm_fire')),
                    ),
                    ElevatedButton(
                      onPressed: () => state.triggerSimulation('SEVERE_FIRE'),
                      child: Text(l.t('sim_severe_fire')),
                    ),
                    OutlinedButton(
                      onPressed: () => state.triggerSimulation('ROBOT_SEQUENCE'),
                      child: Text(l.t('sim_robot_seq')),
                    ),
                    OutlinedButton(
                      onPressed: () => state.triggerSimulation('CLEAR_FIRE'),
                      child: Text(l.t('sim_clear_fire')),
                    ),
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
                Row(
                  children: [
                    const Icon(Icons.wifi_rounded, color: AppTheme.warningAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l.t('wifi_ap_setup'),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(l.t('wifi_ap_desc'),
                    style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 12, height: 1.5)),
                const SizedBox(height: 12),
                Text(l.t('backend_url'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _urlCtrl)),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => state.setBackendUrl(_urlCtrl.text),
                      child: Text(l.t('save')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(l.t('robot_local_ip'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _robotIpCtrl)),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => state.setRobotLocalIp(_robotIpCtrl.text),
                      child: Text(l.t('save')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
