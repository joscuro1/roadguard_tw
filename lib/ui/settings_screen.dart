import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../location/drive_service.dart';
import '../settings/app_settings.dart';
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
            title: Text('Settings', style: GoogleFonts.rajdhani(fontWeight: FontWeight.w700)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              _Section(
                title: 'Vehicle',
                hint: 'Alerts match the roads that type can use.',
                child: _VehicleGrid(
                  value: s.value.vehicleMode,
                  onChange: s.setVehicleMode,
                ),
              ),
              _Section(
                title: 'Elevated only',
                hint: 'Only poles on freeways, expressways, and named viaducts. Turn off when you leave the elevated road.',
                child: Row(
                  children: [
                    const Expanded(child: Text('Don’t alert under bridges')),
                    Switch.adaptive(
                      value: s.value.elevatedOnly,
                      onChanged: s.setElevatedOnly,
                    ),
                  ],
                ),
              ),
              _Section(
                title: 'Direction',
                hint: 'Only poles facing your travel direction. Opposite carriageway stays quiet.',
                child: Row(
                  children: [
                    const Expanded(child: Text('My direction only')),
                    Switch.adaptive(
                      value: s.value.myDirectionOnly,
                      onChanged: s.setMyDirectionOnly,
                    ),
                  ],
                ),
              ),
              _Section(
                title: 'Alert distance',
                hint: 'Voice and UI fire when a pole is this close ahead.',
                child: _Segmented(
                  value: '${s.value.alertDistanceM}',
                  options: [for (final d in alertDistances) ('$d', '$d m')],
                  onChange: (v) => s.setAlertDistance(int.parse(v)),
                ),
              ),
              _Section(
                title: 'Voice',
                hint: 'English. Silent below 15 km/h and within grace.',
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Spoken alerts')),
                        Switch.adaptive(
                          value: s.value.voiceEnabled,
                          onChanged: s.setVoiceEnabled,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        const Expanded(child: Text('Volume')),
                        Text(
                          '${(s.value.voiceVolume * 100).round()}',
                          style: GoogleFonts.rajdhani(color: Rg.subtle),
                        ),
                      ],
                    ),
                    Slider(
                      value: s.value.voiceVolume,
                      onChanged: s.value.voiceEnabled ? s.setVoiceVolume : null,
                      activeColor: Rg.cyan,
                    ),
                  ],
                ),
              ),
              _Section(
                title: 'Grace',
                hint: 'Show the camera on the gauge, but stay silent until you exceed limit + grace.',
                child: _Segmented(
                  value: '${s.value.graceKmh}',
                  options: [for (final g in graceOptions) ('$g', g == 0 ? '0' : '+$g')],
                  onChange: (v) => s.setGrace(int.parse(v)),
                ),
              ),
              _Section(
                title: 'Display',
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Keep screen on'),
                          const SizedBox(height: 2),
                          Text('While speed is above 10 km/h', style: TextStyle(fontSize: 12, color: Rg.muted)),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: s.value.keepScreenOn,
                      onChanged: s.setKeepScreenOn,
                    ),
                  ],
                ),
              ),
              _Section(
                title: 'Appearance',
                hint: 'Dark is better at night. Light is for daytime glare.',
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Light mode'),
                          const SizedBox(height: 2),
                          Text('Bright screens and cards', style: TextStyle(fontSize: 12, color: Rg.muted)),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: s.value.lightMode,
                      onChanged: s.setLightMode,
                    ),
                  ],
                ),
              ),
              _Section(
                title: 'Overlay',
                hint: 'Float a speed bubble over Maps. No notification banners — voice and the bubble only.',
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Floating display'),
                              const SizedBox(height: 2),
                              Text(
                                'Hides the main screen. Drag the bubble. Tap it or × to restore and hide the bubble.',
                                style: TextStyle(fontSize: 12, color: Rg.muted),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: s.value.floatingDisplay,
                          onChanged: (v) => service.applyOverlaySetting(v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Background mode'),
                              const SizedBox(height: 2),
                              Text(
                                'Keep detecting while RoadGuard is in the background.',
                                style: TextStyle(fontSize: 12, color: Rg.muted),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: s.value.backgroundMode,
                          onChanged: s.setBackgroundMode,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _Section(
                title: 'Battery (Android)',
                child: Text(
                  'On some phones, battery savers pause location after a few minutes under Google Maps. Set RoadGuard TW to Unrestricted if alerts drop off.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
              ),
              _Section(
                title: 'Close app',
                hint: 'Fully quit. Stops GPS, the floating bubble, and background detection.',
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
        );
      },
    );
  }
}

class _VehicleGrid extends StatelessWidget {
  const _VehicleGrid({required this.value, required this.onChange});
  final VehicleMode value;
  final ValueChanged<VehicleMode> onChange;

  static const _cards = [
    (VehicleMode.full, 'Full', 'Every official pole alerts.', Icons.directions_car, Icons.two_wheeler),
    (VehicleMode.car, 'Car', 'Skip slow-lane poles.', Icons.directions_car, null),
    (VehicleMode.motorcycle, 'Motorcycle', 'Skip freeway (國道) poles.', Icons.sports_motorsports, null),
    (VehicleMode.scooter, 'Scooter', 'Skip freeway, expressway, and fast-lane poles.', Icons.two_wheeler, null),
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
        childAspectRatio: 0.95,
      ),
      itemBuilder: (_, i) {
        final c = _cards[i];
        final on = c.$1 == value;
        return GestureDetector(
          onTap: () => onChange(c.$1),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            decoration: BoxDecoration(
              color: on ? Rg.dial : Rg.phone,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? Rg.cyan : Rg.line),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(c.$4, size: 28, color: on ? Rg.text : Rg.subtle),
                    if (c.$5 != null) ...[
                      const SizedBox(width: 6),
                      Icon(c.$5, size: 24, color: on ? Rg.text : Rg.subtle),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(c.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  c.$3,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, height: 1.3, color: Rg.muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.hint, required this.child});
  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Rg.elevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Rg.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Rg.subtle)),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Text(hint!, style: TextStyle(fontSize: 12, height: 1.4, color: Rg.muted)),
            )
          else
            const SizedBox(height: 10),
          child,
        ],
      ),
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
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: o.$1 == value ? Rg.text : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    o.$2,
                    style: GoogleFonts.rajdhani(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: o.$1 == value ? Rg.page : Rg.subtle,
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
