import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common_widgets.dart';

class FloorPlanViewerScreen extends StatefulWidget {
  final String apartmentId;
  const FloorPlanViewerScreen({super.key, required this.apartmentId});

  @override
  State<FloorPlanViewerScreen> createState() => _FloorPlanViewerScreenState();
}

class _FloorPlanViewerScreenState extends State<FloorPlanViewerScreen> {
  PdfController? _pdfController;
  String? _selectedRoomIdForPlacement;
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    try {
      final state = context.read<AppState>();
      final Uint8List bytes = await state.api.downloadFloorPlanBytes(widget.apartmentId);
      _pdfController = PdfController(document: PdfDocument.openData(bytes));
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();
    final apt = state.apartments.where((a) => a.id == widget.apartmentId).firstOrNull;
    if (apt == null) return const Scaffold(body: Center(child: Text('Not found')));

    final activeRoomIds = state.activeEvents
        .where((e) => e.apartmentId == apt.id && e.roomId != null)
        .map((e) => e.roomId!)
        .toSet();

    return Scaffold(
      appBar: AppBar(title: Text('${l.t('floor_plan_viewer')} — ${apt.name}')),
      body: Column(
        children: [
          if (apt.rooms.isNotEmpty)
            Container(
              color: AppTheme.navySurface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedRoomIdForPlacement,
                      hint: Text(l.t('select_room_to_place')),
                      items: apt.rooms
                          .map((r) => DropdownMenuItem(value: r.id, child: Text('${r.name} (${r.roomCode})')))
                          .toList(),
                      onChanged: (v) => setState(() => _selectedRoomIdForPlacement = v),
                    ),
                  ),
                ],
              ),
            ),
          if (_selectedRoomIdForPlacement != null)
            Container(
              width: double.infinity,
              color: AppTheme.infoBlue.withOpacity(0.15),
              padding: const EdgeInsets.all(8),
              child: Text(
                l.t('tap_to_place_room'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.infoBlue, fontSize: 12),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                    ? Center(child: Text(_loadError!, style: const TextStyle(color: AppTheme.fireRed)))
                    : LayoutBuilder(
                        builder: (ctx, constraints) {
                          return InteractiveViewer(
                            maxScale: 4.0,
                            child: GestureDetector(
                              onTapUp: (details) async {
                                if (_selectedRoomIdForPlacement == null) return;
                                final nx = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
                                final ny = (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
                                await state.updateRoomPosition(
                                    apt.id, _selectedRoomIdForPlacement!, nx, ny);
                              },
                              child: Stack(
                                children: [
                                  SizedBox(
                                    width: constraints.maxWidth,
                                    height: constraints.maxHeight,
                                    child: PdfView(controller: _pdfController!),
                                  ),
                                  ...apt.rooms.where((r) => r.markerX != null && r.markerY != null).map((r) {
                                    final isFire = activeRoomIds.contains(r.id);
                                    final sensor = state.sensors.where((s) => s.roomId == r.id).firstOrNull;
                                    final badgeColor = isFire
                                        ? AppTheme.fireRed
                                        : statusColor(sensor?.detectionStatus ?? 'OFFLINE');
                                    return Positioned(
                                      left: (r.markerX! * constraints.maxWidth) - 48,
                                      top: (r.markerY! * constraints.maxHeight) - 24,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isFire
                                              ? AppTheme.fireRed.withOpacity(0.92)
                                              : AppTheme.navyBackground.withOpacity(0.88),
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: badgeColor, width: isFire ? 2.5 : 1.5),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  isFire ? Icons.local_fire_department : Icons.sensors,
                                                  color: isFire ? Colors.white : badgeColor,
                                                  size: 16,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  r.name,
                                                  style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                            if (sensor != null)
                                              Text(
                                                '${sensor.deviceCode}: ${sensor.detectionStatus}',
                                                style: const TextStyle(color: Colors.white70, fontSize: 10),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
