import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/pass_log.dart';
import '../location/drive_service.dart';
import '../location/overlay_bridge.dart';
import 'theme.dart';

class PassLogScreen extends StatelessWidget {
  const PassLogScreen({super.key, required this.service, this.rideId});
  final DriveService service;
  final String? rideId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: service.passes,
      builder: (context, _) {
        final ride = rideId ?? service.rideId;
        final rows = rideId == null
            ? service.passes.entries
            : service.passes.entries.where((e) => e.rideId == rideId).toList();
        final thisRide = rows.where((e) => e.rideId == ride).toList();
        final prev = rideId == null ? rows.where((e) => e.rideId != ride).toList() : const <PassEntry>[];
        return Scaffold(
          backgroundColor: Rg.phone,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.chevron_left, size: 28, color: Rg.subtle),
                    ),
                    Text(
                      'Pass log',
                      style: GoogleFonts.rajdhani(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 32),
                    children: [
                      Text(
                        rideId == null ? 'This ride' : 'This trip',
                        style: GoogleFonts.notoSansTc(fontSize: 11, letterSpacing: 1.2, color: Rg.muted),
                      ),
                      if (thisRide.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            'No alerts this ride yet',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.notoSansTc(fontSize: 14, color: Rg.subtle),
                          ),
                        )
                      else
                        ...thisRide.map((row) => _PassRow(row: row, thisRide: true)),
                      if (prev.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text('Earlier', style: GoogleFonts.notoSansTc(fontSize: 11, letterSpacing: 1.2, color: Rg.muted)),
                        ...prev.map((row) => _PassRow(row: row, thisRide: false)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PassRow extends StatelessWidget {
  const _PassRow({required this.row, required this.thisRide});
  final PassEntry row;
  final bool thisRide;

  @override
  Widget build(BuildContext context) {
    final line = passLine(row, thisRide: thisRide);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                line,
                style: GoogleFonts.notoSansTc(fontSize: 13, height: 1.45, color: Rg.text),
              ),
            ),
          ),
          IconButton(
            tooltip: '分享',
            onPressed: () => OverlayBridge.shareText(line),
            icon: Icon(Icons.share_outlined, size: 18, color: Rg.subtle),
          ),
        ],
      ),
    );
  }
}
