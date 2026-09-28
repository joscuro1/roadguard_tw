import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/pass_log.dart';
import '../data/trip_log.dart';
import '../location/drive_service.dart';
import 'pass_log_screen.dart';
import 'theme.dart';

class TripLogScreen extends StatelessWidget {
  const TripLogScreen({super.key, required this.service});
  final DriveService service;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([service.trips, service.passes]),
      builder: (context, _) {
        final cards = _cards(service);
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
                      'Trip log',
                      style: GoogleFonts.rajdhani(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      for (final card in cards) _TripCard(service: service, card: card),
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

class _TripCardData {
  const _TripCardData({
    required this.rideId,
    required this.title,
    required this.when,
    required this.minutes,
    required this.distanceKm,
    required this.maxKmh,
    required this.avgKmh,
    required this.counts,
  });

  final String rideId;
  final String title;
  final String when;
  final int minutes;
  final double distanceKm;
  final int maxKmh;
  final int avgKmh;
  final List<MapEntry<String, int>> counts;
}

List<_TripCardData> _cards(DriveService service) {
  final ids = <String>[service.rideId];
  for (final trip in service.trips.trips) {
    if (!ids.contains(trip.rideId)) ids.add(trip.rideId);
  }
  for (final pass in service.passes.entries) {
    if (!ids.contains(pass.rideId)) ids.add(pass.rideId);
  }
  return [
    for (final id in ids) _card(service, id),
  ];
}

_TripCardData _card(DriveService service, String rideId) {
  final trip = service.trips.find(rideId);
  final passes = service.passes.entries.where((e) => e.rideId == rideId).toList();
  final counts = <String, int>{};
  for (final pass in passes) {
    final label = passTypeEn(pass.typeLabel);
    counts[label] = (counts[label] ?? 0) + 1;
  }
  var started = trip?.startedAt ?? 0;
  var ended = trip?.endedAt ?? 0;
  if (passes.isNotEmpty) {
    final times = passes.map((e) => e.atMs);
    final first = times.reduce((a, b) => a < b ? a : b);
    final last = times.reduce((a, b) => a > b ? a : b);
    if (started == 0 || first < started) started = first;
    if (last > ended) ended = last;
  }
  final minutes = started > 0 && ended > started ? ((ended - started) / 60000).round() : 0;
  final current = rideId == service.rideId;
  return _TripCardData(
    rideId: rideId,
    title: current ? 'This ride' : _dayLabel(started),
    when: started == 0 ? '—' : '${_hm(started)}–${_hm(ended == 0 ? started : ended)}',
    minutes: minutes,
    distanceKm: (trip?.distanceM ?? 0) / 1000,
    maxKmh: trip?.maxKmh ?? 0,
    avgKmh: trip?.avgKmh ?? 0,
    counts: counts.entries.toList(),
  );
}

String _hm(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

String _dayLabel(int ms) {
  if (ms == 0) return 'Earlier';
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  if (day == today) return 'Today';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
  return '${t.month}/${t.day}';
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.service, required this.card});
  final DriveService service;
  final _TripCardData card;

  @override
  Widget build(BuildContext context) {
    final countLine = card.counts.isEmpty ? 'No alerts' : card.counts.map((e) => '${e.key} ${e.value}').join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Rg.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Rg.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => PassLogScreen(service: service, rideId: card.rideId),
            ));
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.route, size: 16, color: Rg.subtle),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        card.title,
                        style: GoogleFonts.rajdhani(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Icon(Icons.chevron_right, color: Rg.muted),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${card.when}${card.minutes > 0 ? ' · ${card.minutes} min' : ''}',
                  style: GoogleFonts.notoSansTc(fontSize: 13, color: Rg.text),
                ),
                const SizedBox(height: 2),
                Text(
                  '${card.distanceKm.toStringAsFixed(1)} km · max ${card.maxKmh} · avg ${card.avgKmh}',
                  style: GoogleFonts.notoSansTc(fontSize: 12, color: Rg.subtle),
                ),
                const SizedBox(height: 2),
                Text(countLine, style: GoogleFonts.notoSansTc(fontSize: 12, color: Rg.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
