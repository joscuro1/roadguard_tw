import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../location/drive_service.dart';
import 'theme.dart';

const appVersion = '1.2.0';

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
          icon: const Icon(Icons.chevron_left, size: 28, color: Rg.subtle),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('About', style: GoogleFonts.rajdhani(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset('assets/images/logo.jpg', width: 112, height: 112, fit: BoxFit.cover),
              ),
              const SizedBox(height: 16),
              Text('RoadGuard TW', style: GoogleFonts.rajdhani(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('Version $appVersion', style: GoogleFonts.rajdhani(fontSize: 13, fontWeight: FontWeight.w600, color: Rg.muted)),
              const SizedBox(height: 4),
              const Text('Free · on-device · auto-detect', style: TextStyle(fontSize: 13, color: Rg.muted)),
            ],
          ),
          const SizedBox(height: 24),
          const _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About me', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                SizedBox(height: 8),
                Text('DEVtoy', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                SizedBox(height: 8),
                Text(
                  'I build RoadGuard TW in Taiwan — a free driving-safety app so you get GPS speed and official fixed-camera warnings without ads on Drive.',
                  style: TextStyle(fontSize: 14, height: 1.45, color: Rg.subtle),
                ),
              ],
            ),
          ),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Source', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                const SizedBox(height: 8),
                const Text('National Police Agency open data', style: TextStyle(fontSize: 15, height: 1.4)),
                const SizedBox(height: 12),
                const Text(
                  'Official fixed speed cameras, freeway poles, and 10 freeway junction / red-light cameras. Average-speed zones, city junction cameras, and mobile units are not included.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Rg.subtle),
                ),
                const SizedBox(height: 12),
                const SelectableText('https://data.gov.tw/dataset/7320', style: TextStyle(color: Rg.cyan, fontSize: 13)),
                const SizedBox(height: 6),
                const SelectableText('https://data.gov.tw/dataset/13940', style: TextStyle(color: Rg.cyan, fontSize: 13)),
                const SizedBox(height: 6),
                const SelectableText('https://data.gov.tw/dataset/100856', style: TextStyle(color: Rg.cyan, fontSize: 13)),
              ],
            ),
          ),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Database', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    text: '${repo.size}',
                    children: [
                      TextSpan(
                        text: '  cameras',
                        style: GoogleFonts.rajdhani(fontSize: 14, fontWeight: FontWeight.w600, color: Rg.muted),
                      ),
                    ],
                  ),
                  style: GoogleFonts.rajdhani(fontSize: 28, fontWeight: FontWeight.w700),
                ),
                Text(
                  'Snapshot ${repo.updatedAt}',
                  style: const TextStyle(fontSize: 13, color: Rg.subtle),
                ),
              ],
            ),
          ),
          const _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Privacy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Rg.muted)),
                SizedBox(height: 8),
                Text(
                  'Detecting starts when Drive opens. Location stays on this device and is never uploaded. Feedback you send is private to the developer. Usage count is an anonymous device id.',
                  style: TextStyle(fontSize: 14, height: 1.45, color: Rg.subtle),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Version $appVersion. Not affiliated with the National Police Agency. Limits and poles can change — drive by the posted sign.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, height: 1.4, color: Rg.muted),
            ),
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
      margin: const EdgeInsets.only(bottom: 12),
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
