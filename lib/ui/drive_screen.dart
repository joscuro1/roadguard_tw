import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/road_en.dart';
import '../location/drive_service.dart';
import '../location/drive_state.dart';
import '../settings/app_settings.dart';
import 'about_screen.dart';
import 'settings_screen.dart';
import 'speed_gauge.dart';
import 'theme.dart';

class DriveScreen extends StatefulWidget {
  const DriveScreen({super.key, required this.service});
  final DriveService service;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> {
  DriveService get service => widget.service;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      service.start();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([service.state, service.settings]),
      builder: (context, _) {
        final d = service.state;
        return Scaffold(
          backgroundColor: Rg.phone,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset('assets/images/logo.jpg', width: 36, height: 36, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RoadGuard TW',
                              style: GoogleFonts.rajdhani(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              d.cameraCount > 0
                                  ? '${vehicleLabels[service.settings.value.vehicleMode] ?? 'Full'}${service.settings.value.elevatedOnly ? ' · elevated' : ''} · ${d.cameraCount} cameras'
                                  : d.phase == DrivePhase.starting
                                      ? 'Detecting…'
                                      : 'Loading cameras…',
                              style: GoogleFonts.notoSansTc(fontSize: 11, color: Rg.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Settings',
                        onPressed: () {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => SettingsScreen(service: service),
                          ));
                        },
                        icon: Icon(Icons.settings_outlined, color: Rg.subtle),
                      ),
                      IconButton(
                        tooltip: 'About',
                        onPressed: () {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => AboutScreen(service: service),
                          ));
                        },
                        icon: Icon(Icons.info_outline, color: Rg.subtle),
                      ),
                      IconButton(
                        tooltip: 'Close app',
                        onPressed: () => confirmShutdown(context, service),
                        icon: Icon(Icons.power_settings_new, color: Rg.subtle),
                      ),
                    ],
                  ),
                ),
                SpeedGauge(
                  speedKmh: d.speedKmh,
                  limitKph: d.limitKph,
                  distanceM: d.distanceM,
                  gpsBars: d.gpsBars,
                  pulseToken: d.pulseToken,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _StatusChip(
                      phase: d.phase,
                      error: d.error,
                      onTap: d.phase == DrivePhase.live ? null : () => service.start(),
                    ),
                    const SizedBox(width: 8),
                    _FloatChip(
                      on: service.settings.value.floatingDisplay,
                      onTap: () async {
                        final next = !service.settings.value.floatingDisplay;
                        await service.applyOverlaySetting(next);
                      },
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: _LocationCaption(d: d),
                ),
                const Spacer(),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LocationCaption extends StatelessWidget {
  const _LocationCaption({required this.d});
  final DriveState d;

  @override
  Widget build(BuildContext context) {
    if (d.camera == null || d.distanceM == null) {
      return Text(
        'No camera ahead',
        textAlign: TextAlign.center,
        style: GoogleFonts.notoSansTc(fontSize: 12, height: 1.35, color: Rg.muted),
      );
    }
    final road = d.camera!.road ?? 'Camera';
    final extra = d.lowConfidence ? ' · heading unknown' : '';
    final en = roadToEn(d.camera!.road);
    return Column(
      children: [
        Text(
          '$road$extra',
          textAlign: TextAlign.center,
          style: GoogleFonts.notoSansTc(fontSize: 12, height: 1.35, color: Rg.subtle),
        ),
        if (en != null) ...[
          const SizedBox(height: 2),
          Text(
            en,
            textAlign: TextAlign.center,
            style: GoogleFonts.notoSansTc(fontSize: 11, height: 1.35, color: Rg.muted),
          ),
        ],
      ],
    );
  }
}

class _FloatChip extends StatelessWidget {
  const _FloatChip({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: on ? Rg.dial : Rg.elevated,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: on ? Rg.cyan.withValues(alpha: 0.5) : Rg.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.picture_in_picture_alt_outlined, size: 14, color: on ? Rg.cyan : Rg.subtle),
            const SizedBox(width: 6),
            Text(
              on ? 'Floating' : 'Float',
              style: GoogleFonts.rajdhani(fontSize: 11, letterSpacing: 0.2, color: on ? Rg.cyan : Rg.subtle),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.phase, this.error, this.onTap});
  final DrivePhase phase;
  final String? error;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final live = phase == DrivePhase.live;
    final label = live ? 'GPS live' : (error ?? 'Getting location…');
    final color = live ? Rg.ok : Rg.muted;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Rg.elevated,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Rg.line),
        ),
        child: Text(label, style: GoogleFonts.rajdhani(fontSize: 11, letterSpacing: 0.2, color: color)),
      ),
    );
  }
}
