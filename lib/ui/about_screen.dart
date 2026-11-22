import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../location/drive_service.dart';
import 'theme.dart';

const appVersion = '1.3.30';

const _datasets = ['NPA 7320', 'NPA 13940', '臺中市 83881', '公路局 105021'];

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.service});
  final DriveService service;

  @override
  Widget build(BuildContext context) {
    final repo = service.repository;
    return Scaffold(
      backgroundColor: Rg.phone,
      appBar: AppBar(
        backgroundColor: Rg.phone,
        leading: IconButton(
          icon: Icon(Icons.chevron_left, size: 28, color: Rg.subtle),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('About', style: GoogleFonts.rajdhani(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset('assets/images/logo.jpg', width: 64, height: 64, fit: BoxFit.cover),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RoadGuard TW',
                      style: GoogleFonts.rajdhani(fontSize: 22, fontWeight: FontWeight.w700, height: 1.05),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'v$appVersion · DEVtoy',
                      style: GoogleFonts.rajdhani(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _Stat(label: 'Cameras', value: '${repo.size}')),
              const SizedBox(width: 8),
              Expanded(child: _Stat(label: 'Snapshot', value: repo.updatedAt)),
            ],
          ),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('What it’s for', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                const SizedBox(height: 8),
                Text(
                  'RoadGuard TW is a speed and camera alert for riding and driving in Taiwan. The home screen is a GPS speedometer. When an official camera is ahead on your side of the road, it shows the speed limit and how far away it is, and it can speak that warning in English.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
                const SizedBox(height: 8),
                Text(
                  'The list is National Police Agency open data: fixed speed poles, freeway cameras, and red-light cameras. It is not a navigation map, and it does not include mobile patrols. Pick Full, Car, Motorcycle, or Scooter so freeway and fast-lane poles can be skipped when they do not apply to you.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
                const SizedBox(height: 8),
                Text(
                  'Pass log keeps each alert from the ride. Trip log, opened when you are stopped, shows the time, distance, and top speed for that ride. Location and the logs stay on this phone. There is no account. Follow the posted sign. This app is not part of the police.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Changelog', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                const SizedBox(height: 8),
                Text('Version $appVersion', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Rg.text)),
                const SizedBox(height: 6),
                Text(
                  '1.3.30 the 21 Nov list. 造橋 104.9 alerts again. A moved 臺中 pole alerts once. A rolled-back source file is not applied.\n'
                  '1.3.29 the vehicle you pick is the filter. Car skips slow lanes. Motorcycle skips 國道. Scooter also skips expressways and the fast lane.\n'
                  '1.3.28 臺9戊線 森永 3.94K–壽卡 9.92K is off the list. 台15 鳳鼻尾 stays one strip.\n'
                  '1.3.27 official 7320 list of 29 Oct: two Kaohsiung poles added, 三民區大中一路/鼎中路口 is gone.\n'
                  '1.3.26 one-way poles follow the official direction. Average-speed ranges stay off the HUD. A freeway row on the same pole is not a second alert.\n'
                  '1.3.25 official 7320 list of 24 Oct: three old sections off the HUD, two 中壢 poles added, renamed poles stay one alert.\n'
                  '1.3.24 the speed number ticks one km/h at a time instead of leaping.\n'
                  '1.3.23 the speed number holds still through GPS wobble.\n'
                  '1.3.22 Settings can switch the HUD to the big speed number.\n'
                  '1.3.21 the power button asks before it quits.\n'
                  '1.3.20 the power button quits the app. It no longer waits on GPS.\n'
                  '1.3.19 the speedometer opens, and the power button stays usable. Vehicle choice sits under the gauge.\n'
                  '1.3.18 the speedometer opens first. The provincial 限 number loads behind it.\n'
                  '1.3.17 provincial roads show a quiet 限 number from the last sign you passed. No voice.\n'
                  '1.3.16 vehicle modes. Full keeps every pole. Car skips slow lanes. Motorcycle skips 國道.\n'
                  '1.3.15 data fix. Bad rows stay in the file and off the speedometer.\n'
                  'Taichung 83881 poles that 7320 missed are added. One strip still.\n'
                  'One-way cameras alert only within the direction cone, from 12 km/h.\n'
                  'Light, Dark, or System, from the Settings dropdown.\n'
                  'One-way cameras stay quiet when you ride the opposite way, from 12 km/h.\n'
                  'Pass log stores the file direction, your heading, and why it fired.\n'
                  'Trip log is a parked summary. Tap a ride for its passes.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Official data', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                const SizedBox(height: 8),
                Text(
                  'NPA open data. Fixed poles and freeway junctions. No average-speed zones, city red-light cams, or mobile units.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in _datasets)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Rg.dial,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: Rg.line),
                        ),
                        child: Text(
                          d,
                          style: TextStyle(fontSize: 11, color: Rg.cyan),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Location stays on this device. Version $appVersion. Not affiliated with the NPA — drive by the posted sign.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, height: 1.4, color: Rg.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: Rg.elevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Rg.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: Rg.muted)),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.rajdhani(fontSize: 18, fontWeight: FontWeight.w700, height: 1),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Rg.elevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Rg.line),
      ),
      child: child,
    );
  }
}
