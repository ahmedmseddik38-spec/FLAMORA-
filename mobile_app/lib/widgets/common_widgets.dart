import 'package:flutter/material.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';

Color statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'FIRE ALERT':
    case 'FIRE_ALERT':
    case 'ESCALATED':
    case 'ACTIVE':
    case 'FAILED':
      return AppTheme.fireRed;
    case 'WARNING':
    case 'SENSOR ERROR':
    case 'MOVING':
    case 'EXTINGUISHING':
      return AppTheme.warningAmber;
    case 'ONLINE':
    case 'NORMAL':
    case 'COMPLETED':
    case 'RESOLVED':
    case 'IDLE':
      return AppTheme.normalGreen;
    default:
      return AppTheme.mutedSlate;
  }
}

class StatusBadge extends StatelessWidget {
  final String label;
  const StatusBadge({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withOpacity(0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class DemoModeBanner extends StatelessWidget {
  const DemoModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.warningAmber.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.warningAmber),
      ),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, color: AppTheme.warningAmber, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l.t('demo_mode_banner'),
              style: const TextStyle(color: AppTheme.warningAmber, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const Spacer(),
            Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(title, style: const TextStyle(color: AppTheme.mutedSlate, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
