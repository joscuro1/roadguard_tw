import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../location/drive_service.dart';
import '../settings/app_settings.dart';
import 'about_screen.dart';
import 'theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.service});
  final DriveService service;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: service.settings,
      builder: (context, _) {
        final s = service.settings;
        return Scaffold(
          backgroundColor: Rg.phone,
          appBar: AppBar(
            backgroundColor: Rg.phone,
            leading: IconButton(
              icon: Icon(Icons.chevron_left, size: 28, color: Rg.subtle),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text('Settings  1.3.28', style: GoogleFonts.rajdhani(fontWeight: FontWeight.w700)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              const _Label('Vehicle'),
              _VehicleGrid(value: s.value.vehicleMode, onChange: s.setVehicleMode),
              const SizedBox(height: 20),
              const _Label('Alerts'),
              _Group(
                children: [
                  _ToggleRow(
                    title: 'My direction only',
                    hint: 'Hide opposite carriageway',
                    value: s.value.myDirectionOnly,
                    onChanged: s.setMyDirectionOnly,
                  ),
                  _ToggleRow(
                    title: 'Elevated only',
                    hint: 'Don’t alert under bridges',
                    value: s.value.elevatedOnly,
                    onChanged: s.setElevatedOnly,
                  ),
                  _Field(
                    title: 'Alert distance',
                    hint: 'Voice and UI when this close',
                    child: _Segmented(
                      value: '${s.value.alertDistanceM}',
                      options: [for (final d in alertDistances) ('$d', '$d m')],
                      onChange: (v) => s.setAlertDistance(int.parse(v)),
                    ),
                  ),
                  _Field(
                    title: 'Grace',
                    hint: 'Silent until limit + grace',
                    child: _Segmented(
                      value: '${s.value.graceKmh}',
                      options: [for (final g in graceOptions) ('$g', g == 0 ? '0' : '+$g')],
                      onChange: (v) => s.setGrace(int.parse(v)),
                    ),
                  ),
                  _ToggleRow(
                    title: 'Spoken alerts',
                    hint: 'English. Quiet below 15 km/h',
                    value: s.value.voiceEnabled,
                    onChanged: s.setVoiceEnabled,
                  ),
                  if (s.value.voiceEnabled)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Expanded(child: Text('Volume', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                              Text(
                                '${(s.value.voiceVolume * 100).round()}',
                                style: GoogleFonts.rajdhani(fontSize: 13, color: Rg.muted),
                              ),
                            ],
                          ),
                          Slider(
                            value: s.value.voiceVolume,
                            onChanged: s.setVoiceVolume,
                            activeColor: Rg.cyan,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const _Label('HUD'),
              _HudPicker(value: s.value.hudStyle, onChange: s.setHudStyle),
              const SizedBox(height: 20),
              const _Label('Display'),
              _Group(
                children: [
                  _Field(
                    title: 'Appearance',
                    hint: 'Light, Dark, or follow the phone',
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Rg.phone,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Rg.line),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<ThemeChoice>(
                          value: s.value.themeMode,
                          isExpanded: true,
                          borderRadius: BorderRadius.circular(12),
                          dropdownColor: Rg.phone,
                          icon: Icon(Icons.expand_more, color: Rg.subtle),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Rg.text),
                          items: [
                            for (final item in const [
                              (ThemeChoice.light, 'Light'),
                              (ThemeChoice.dark, 'Dark'),
                              (ThemeChoice.system, 'System'),
                            ])
                              DropdownMenuItem(
                                value: item.$1,
                                child: Text(item.$2, style: TextStyle(color: Rg.text, fontSize: 14)),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) s.setThemeMode(v);
                          },
                        ),
                      ),
                    ),
                  ),
                  _ToggleRow(
                    title: 'Keep screen on',
                    hint: 'While faster than 10 km/h',
                    value: s.value.keepScreenOn,
                    onChanged: s.setKeepScreenOn,
                  ),
                  _ToggleRow(
                    title: 'Floating display',
                    hint: 'Bubble over Maps. Tap to restore',
                    value: s.value.floatingDisplay,
                    onChanged: (v) => service.applyOverlaySetting(v),
                  ),
                  _ToggleRow(
                    title: 'Background mode',
                    hint: 'Keep detecting when minimized',
                    value: s.value.backgroundMode,
                    onChanged: s.setBackgroundMode,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const _Label('Battery'),
              _Group(
                children: [
                  const _BatteryRow(),
                  _ToggleRow(
                    title: '省電',
                    hint: 'Slower GPS after a trip. Off keeps full GPS while the screen is on.',
                    value: s.value.powerSaver,
                    onChanged: s.setPowerSaver,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _Group(
                children: [
                  InkWell(
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => AboutScreen(service: service),
                      ));
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('About', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text('Version, sources, privacy', style: TextStyle(fontSize: 12, height: 1.3, color: Rg.subtle)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: Rg.muted),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _Group(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => confirmShutdown(context, service),
                        icon: Icon(Icons.power_settings_new, size: 18, color: Rg.alert),
                        label: Text('Force close', style: TextStyle(color: Rg.alert)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Rg.alert,
                          side: BorderSide(color: Rg.alert.withValues(alpha: 0.45)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(Divider(height: 1, indent: 16, endIndent: 16, color: Rg.line));
      }
      items.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: Rg.elevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Rg.line),
      ),
      child: Column(children: items),
    );
  }
}

class _BatteryRow extends StatefulWidget {
  const _BatteryRow();

  @override
  State<_BatteryRow> createState() => _BatteryRowState();
}

class _BatteryRowState extends State<_BatteryRow> with WidgetsBindingObserver {
  bool unrestricted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final on = await Permission.ignoreBatteryOptimizations.isGranted;
    if (mounted) setState(() => unrestricted = on);
  }

  Future<void> _open() async {
    if (!unrestricted) {
      await Permission.ignoreBatteryOptimizations.request();
      await _refresh();
    }
    if (!unrestricted) await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: _open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Unrestricted battery', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    unrestricted
                        ? 'On. GPS can keep running under Maps.'
                        : 'Tap to allow. Stops Maps from pausing GPS.',
                    style: TextStyle(fontSize: 12, height: 1.3, color: Rg.subtle),
                  ),
                ],
              ),
            ),
            Text(
              unrestricted ? 'On' : 'Fix',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: unrestricted ? Rg.ok : Rg.cyan),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.hint,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(hint, style: TextStyle(fontSize: 12, height: 1.3, color: Rg.subtle)),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            thumbColor: WidgetStateProperty.resolveWith((states) {
              return Colors.white;
            }),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) return Rg.cyan;
              return Rg.isLight ? const Color(0xFFD5DBE3) : const Color(0xFF3A414C);
            }),
            trackOutlineColor: WidgetStateProperty.all(
              Rg.isLight ? const Color(0xFFC5CDD6) : const Color(0xFF3A414C),
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.title, required this.hint, required this.child});
  final String title;
  final String hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(hint, style: TextStyle(fontSize: 12, color: Rg.subtle)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _HudPicker extends StatelessWidget {
  const _HudPicker({required this.value, required this.onChange});
  final HudStyle value;
  final ValueChanged<HudStyle> onChange;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final item in const [
          (HudStyle.gauge, 'Gauge', 'Dial speedometer'),
          (HudStyle.numbers, 'Numbers', 'Big speed and bar'),
        ])
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: item.$1 == HudStyle.numbers ? 8 : 0),
              child: Material(
                color: value == item.$1 ? Rg.phone : Rg.elevated,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onChange(item.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: value == item.$1 ? Rg.cyan : Rg.line),
                    ),
                    child: Column(
                      children: [
                        Text(item.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(item.$3, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Rg.muted)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VehicleGrid extends StatelessWidget {
  const _VehicleGrid({required this.value, required this.onChange});
  final VehicleMode value;
  final ValueChanged<VehicleMode> onChange;

  static const _cards = [
    (VehicleMode.full, 'Full', 'Every official pole', Icons.directions_car, Icons.two_wheeler),
    (VehicleMode.car, 'Car', 'Skip slow-lane poles', Icons.directions_car, null),
    (VehicleMode.motorcycle, 'Motorcycle', 'Skip freeway 國道', Icons.sports_motorsports, null),
    (VehicleMode.scooter, 'Scooter', 'Skip freeway, expressway & fast lane', Icons.two_wheeler, null),
  ];

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _cards.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.15,
      ),
      itemBuilder: (_, i) {
        final c = _cards[i];
        final on = c.$1 == value;
        return GestureDetector(
          onTap: () => onChange(c.$1),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
            decoration: BoxDecoration(
              color: on ? Rg.phone : Rg.elevated,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? Rg.cyan : Rg.line, width: on ? 1.5 : 1),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(c.$4, size: 24, color: on ? Rg.cyan : Rg.subtle),
                    if (c.$5 != null) ...[
                      const SizedBox(width: 6),
                      Icon(c.$5, size: 22, color: on ? Rg.cyan : Rg.subtle),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(c.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  c.$3,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, height: 1.25, color: Rg.muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.value, required this.options, required this.onChange});
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Rg.dial, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (final o in options)
            Expanded(
              child: GestureDetector(
                onTap: () => onChange(o.$1),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: o.$1 == value ? Rg.cyan : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    o.$2,
                    style: GoogleFonts.rajdhani(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: o.$1 == value ? Colors.white : Rg.subtle,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> confirmShutdown(BuildContext context, DriveService service) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => AlertDialog(
      backgroundColor: Rg.elevated,
      title: Text('Close RoadGuard TW?', style: GoogleFonts.rajdhani(fontWeight: FontWeight.w700)),
      content: Text(
        'Stops GPS, voice alerts, and the floating bubble. Fully quits the app.',
        style: GoogleFonts.notoSansTc(fontSize: 14, height: 1.4, color: Rg.subtle),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Cancel', style: TextStyle(color: Rg.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('Close app', style: TextStyle(color: Rg.alert)),
        ),
      ],
    ),
  );
  if (ok == true) await service.shutdown();
}
