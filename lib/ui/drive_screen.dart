import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/pass_log.dart';
import '../data/road_en.dart';
import '../location/drive_service.dart';
import '../location/drive_state.dart';
import '../settings/app_settings.dart';
import 'pass_log_screen.dart';
import 'settings_screen.dart';
import 'speed_gauge.dart';
import 'digits_hud.dart';
import 'theme.dart';
import 'trip_log_screen.dart';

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
  bool _tripOpen = false;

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
      final closeLogs = _passOpen || _tripOpen;
      if (!closeMenu && !closeLogs) return;
      setState(() {
        _menuEnabled = false;
        _menuOpen = false;
      });
      if (closeLogs) {
        _passOpen = false;
        _tripOpen = false;
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      return;
    }
    _zeroSince ??= DateTime.now();
    final enabled = DateTime.now().difference(_zeroSince!).inMilliseconds >= passStopMs;
    if (enabled != _menuEnabled) setState(() => _menuEnabled = enabled);
  }

  Future<void> _openTripLog() async {
    setState(() => _menuOpen = false);
    _tripOpen = true;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TripLogScreen(service: service),
    ));
    if (!mounted) return;
    _tripOpen = false;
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
        final askVehicle = service.settings.ready &&
            !service.settings.value.vehicleAsked &&
            d.speedKmh <= 0;
        return Scaffold(
          backgroundColor: Rg.phone,
          body: SafeArea(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (service.settings.value.hudStyle == HudStyle.numbers)
                  DigitsHud(
                    speedKmh: d.speedKmh,
                    cameraCount: d.cameraCount,
                    overLimit: d.overLimit,
                    waiting: d.phase != DrivePhase.live,
                    status: digitsStatus(
                      live: d.phase == DrivePhase.live,
                      error: d.error,
                      road: d.camera?.road,
                      lowConfidence: d.lowConfidence,
                      hasCamera: d.camera != null && d.distanceM != null,
                    ),
                    limitLine: d.roadLimitKmh == null ? null : '限 ${d.roadLimitKmh}',
                    menuEnabled: _menuEnabled,
                    floatOn: service.settings.value.floatingDisplay,
                    onSettings: () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => SettingsScreen(service: service),
                      ));
                    },
                    onFloat: () {
                      unawaited(service.applyOverlaySetting(!service.settings.value.floatingDisplay));
                    },
                    onMore: () => setState(() => _menuOpen = !_menuOpen),
                    onStop: () => unawaited(confirmShutdown(context, service)),
                    ask: askVehicle
                        ? _VehicleAsk(onPick: (mode) => unawaited(service.settings.setVehicleMode(mode)))
                        : null,
                  )
                else
                  Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 0, 4),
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
                                      ? '${d.cameraCount} cameras'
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
                            tooltip: 'Logs',
                            visualDensity: VisualDensity.compact,
                            onPressed: _menuEnabled
                                ? () => setState(() => _menuOpen = !_menuOpen)
                                : null,
                            icon: Icon(
                              Icons.more_horiz,
                              color: _menuEnabled ? Rg.text : Rg.muted.withValues(alpha: 0.45),
                            ),
                          ),
                          IconButton(
                            tooltip: service.settings.value.floatingDisplay ? 'Floating' : 'Float',
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final next = !service.settings.value.floatingDisplay;
                              await service.applyOverlaySetting(next);
                            },
                            icon: Icon(
                              Icons.picture_in_picture_alt_outlined,
                              color: service.settings.value.floatingDisplay ? Rg.cyan : Rg.subtle,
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
                            tooltip: 'Close app',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => unawaited(confirmShutdown(context, service)),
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
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                        child: Column(
                          children: [
                            d.phase == DrivePhase.live
                                ? _LocationCaption(d: d)
                                : _StatusChip(
                                    phase: d.phase,
                                    error: d.error,
                                    onTap: () => service.start(),
                                  ),
                            if (askVehicle) ...[
                              const SizedBox(height: 16),
                              _VehicleAsk(
                                onPick: (mode) => unawaited(service.settings.setVehicleMode(mode)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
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
                    top: service.settings.value.hudStyle == HudStyle.numbers ? null : 52,
                    bottom: service.settings.value.hudStyle == HudStyle.numbers ? 96 : null,
                    right: service.settings.value.hudStyle == HudStyle.numbers ? 24 : 108,
                    child: _RideMenu(
                      onPass: () => _openPassLog(),
                      onTrip: () => _openTripLog(),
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
  const _RideMenu({required this.onPass, required this.onTrip});
  final VoidCallback onPass;
  final VoidCallback onTrip;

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
                padding: const EdgeInsets.fromLTRB(14, 12, 16, 10),
                child: Row(
                  children: [
                    Icon(Icons.checklist, size: 18, color: Rg.subtle),
                    const SizedBox(width: 10),
                    Text('Pass log', style: GoogleFonts.rajdhani(fontSize: 16, fontWeight: FontWeight.w700, color: Rg.text)),
                  ],
                ),
              ),
            ),
            InkWell(
              onTap: onTrip,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 16, 12),
                child: Row(
                  children: [
                    Icon(Icons.route, size: 18, color: Rg.subtle),
                    const SizedBox(width: 10),
                    Text('Trip log', style: GoogleFonts.rajdhani(fontSize: 16, fontWeight: FontWeight.w700, color: Rg.text)),
                  ],
                ),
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
      return Column(
        children: [
          Text(
            'No camera ahead',
            textAlign: TextAlign.center,
            style: GoogleFonts.notoSansTc(fontSize: 12, height: 1.35, color: Rg.muted),
          ),
          ..._roadLimit(d),
        ],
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
        ..._roadLimit(d),
      ],
    );
  }

  List<Widget> _roadLimit(DriveState d) {
    if (d.roadLimitKmh == null) return const <Widget>[];
    return [
      const SizedBox(height: 4),
      Text(
        '限 ${d.roadLimitKmh}',
        textAlign: TextAlign.center,
        style: GoogleFonts.notoSansTc(fontSize: 12, height: 1.2, color: Rg.subtle),
      ),
    ];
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

class _VehicleAsk extends StatelessWidget {
  const _VehicleAsk({required this.onPick});
  final ValueChanged<VehicleMode> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          'Which vehicle?',
          style: GoogleFonts.rajdhani(fontSize: 16, fontWeight: FontWeight.w700, color: Rg.text),
        ),
        const SizedBox(height: 8),
        for (final mode in VehicleMode.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: Rg.elevated,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: Rg.line),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onPick(mode),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              vehicleLabels[mode] ?? mode.name,
                              style: GoogleFonts.rajdhani(fontSize: 15, fontWeight: FontWeight.w700, color: Rg.text),
                            ),
                            Text(
                              _vehicleHint(mode),
                              style: GoogleFonts.notoSansTc(fontSize: 11, height: 1.3, color: Rg.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

String _vehicleHint(VehicleMode mode) {
  switch (mode) {
    case VehicleMode.full:
      return 'Every official pole';
    case VehicleMode.car:
      return 'Skip slow-lane poles';
    case VehicleMode.motorcycle:
      return 'Skip freeway poles';
    case VehicleMode.scooter:
      return 'Skip freeway, expressway, and fast lane';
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
