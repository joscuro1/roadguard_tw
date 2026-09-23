import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/pass_log.dart';
import '../data/road_en.dart';
import '../location/drive_service.dart';
import '../location/drive_state.dart';
import '../settings/app_settings.dart';
import 'about_screen.dart';
import 'pass_log_screen.dart';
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
  Timer? _stopWatch;
  DateTime? _zeroSince;
  bool _menuEnabled = false;
  bool _menuOpen = false;
  bool _passOpen = false;

  @override
  void initState() {
    super.initState();
    _stopWatch = Timer.periodic(const Duration(milliseconds: 250), (_) => _onStopTick());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      service.start();
    });
  }

  @override
  void dispose() {
    _stopWatch?.cancel();
    super.dispose();
  }

  void _onStopTick() {
    if (!mounted) return;
    final moving = service.state.speedKmh > 0;
    if (moving) {
      _zeroSince = null;
      final closeMenu = _menuOpen || _menuEnabled;
      final closePass = _passOpen;
      if (!closeMenu && !closePass) return;
      setState(() {
        _menuEnabled = false;
        _menuOpen = false;
      });
      if (closePass) {
        _passOpen = false;
        Navigator.of(context).maybePop();
      }
      return;
    }
    _zeroSince ??= DateTime.now();
    final enabled = DateTime.now().difference(_zeroSince!).inMilliseconds >= passStopMs;
    if (enabled != _menuEnabled) setState(() => _menuEnabled = enabled);
  }

  Future<void> _openPassLog() async {
    setState(() => _menuOpen = false);
    _passOpen = true;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PassLogScreen(service: service),
    ));
    if (!mounted) return;
    _passOpen = false;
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
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 4, 4),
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
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.rajdhani(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  d.cameraCount > 0
                                      ? '${vehicleLabels[service.settings.value.vehicleMode] ?? 'Full'}${service.settings.value.elevatedOnly ? ' · elevated' : ''} · ${d.cameraCount} cameras'
                                      : d.phase == DrivePhase.starting
                                          ? 'Detecting…'
                                          : 'Loading cameras…',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.notoSansTc(fontSize: 11, color: Rg.muted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Settings',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => SettingsScreen(service: service),
                              ));
                            },
                            icon: Icon(Icons.settings_outlined, color: Rg.subtle),
                          ),
                          IconButton(
                            tooltip: 'About',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => AboutScreen(service: service),
                              ));
                            },
                            icon: Icon(Icons.info_outline, color: Rg.subtle),
                          ),
                          IconButton(
                            tooltip: 'Close app',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => confirmShutdown(context, service),
                            icon: Icon(Icons.power_settings_new, color: Rg.subtle),
                          ),
                          IconButton(
                            tooltip: '更多',
                            visualDensity: VisualDensity.compact,
                            onPressed: _menuEnabled
                                ? () => setState(() => _menuOpen = !_menuOpen)
                                : null,
                            icon: Icon(
                              Icons.more_horiz,
                              color: _menuEnabled ? Rg.text : Rg.muted.withValues(alpha: 0.45),
                            ),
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
                if (_menuOpen && _menuEnabled) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => setState(() => _menuOpen = false),
                    ),
                  ),
                  Positioned(
                    top: 52,
                    right: 8,
                    child: _RideMenu(
                      onPass: () => _openPassLog(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RideMenu extends StatelessWidget {
  const _RideMenu({required this.onPass});
  final VoidCallback onPass;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Rg.phone,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Rg.line),
      ),
      child: SizedBox(
        width: 216,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onPass,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('過點紀錄', style: GoogleFonts.rajdhani(fontSize: 16, fontWeight: FontWeight.w700, color: Rg.text)),
                    Text('Pass log', style: GoogleFonts.notoSansTc(fontSize: 11, color: Rg.muted)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('路線紀錄', style: GoogleFonts.rajdhani(fontSize: 16, fontWeight: FontWeight.w700, color: Rg.muted)),
                        Text('Trip log', style: GoogleFonts.notoSansTc(fontSize: 11, color: Rg.muted)),
                      ],
                    ),
                  ),
                  Text('即將推出', style: GoogleFonts.notoSansTc(fontSize: 11, color: Rg.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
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
