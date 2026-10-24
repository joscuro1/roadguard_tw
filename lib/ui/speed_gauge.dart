import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';

import 'theme.dart';

const _maxSpeed = 200.0;
const _tickStep = 20.0;
const _minorStep = 10.0;
const _sweep = 155.0;
const _tauUp = 0.55;
const _tauDown = 0.38;

double _angleForSpeed(double speed) {
  final pct = (speed / _maxSpeed).clamp(0.0, 1.0);
  return -_sweep + pct * (_sweep * 2);
}

Color _gaugeColor(double speed, int? limit, bool camNear) {
  if (!camNear || limit == null) return Rg.ok;
  final overBy = speed - limit;
  if (overBy > 15) return Rg.alert;
  if (overBy > 0) return Rg.warn;
  return Rg.ok;
}

Color _limitColor(double speed, int? limit, bool camNear) {
  if (!camNear || limit == null) return Rg.muted;
  final overBy = speed - limit;
  if (overBy > 15) return Rg.alert;
  if (overBy > 0) return Rg.warn;
  if (speed > limit * 0.85) return Rg.warn;
  return Rg.ok;
}

class SpeedGauge extends StatefulWidget {
  const SpeedGauge({
    super.key,
    required this.speedKmh,
    required this.limitKph,
    required this.distanceM,
    required this.gpsBars,
    required this.pulseToken,
  });

  final int speedKmh;
  final int? limitKph;
  final int? distanceM;
  final int gpsBars;
  final int pulseToken;

  @override
  State<SpeedGauge> createState() => _SpeedGaugeState();
}

class _SpeedGaugeState extends State<SpeedGauge> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _display = 0;
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _display = widget.speedKmh.toDouble();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 1 / 60
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;
    final target = widget.speedKmh.toDouble();
    final tau = target < _display ? _tauDown : _tauUp;
    final k = 1 - math.exp(-dt / tau);
    var next = _display + (target - _display) * k;
    final maxStep = 8 * dt;
    if (next > _display + maxStep) next = _display + maxStep;
    if (next < _display - maxStep) next = _display - maxStep;
    if ((next - target).abs() < 0.04) next = target;
    if (next == _display) return;
    setState(() => _display = next);
  }

  @override
  Widget build(BuildContext context) {
    final camNear = widget.distanceM != null;
    final color = _gaugeColor(_display, widget.limitKph, camNear);
    final limColor = _limitColor(_display, widget.limitKph, camNear);
    final shown = _display.round();
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 28, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text('LIMIT', style: GoogleFonts.rajdhani(fontSize: 9, letterSpacing: 2, color: Rg.muted)),
                        const SizedBox(height: 2),
                        Text(
                          camNear && widget.limitKph != null ? '${widget.limitKph}' : '—',
                          style: GoogleFonts.rajdhani(fontSize: 26, fontWeight: FontWeight.w700, color: limColor, height: 1),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 36, color: Rg.line),
                  Expanded(
                    child: Column(
                      children: [
                        Text('DIST', style: GoogleFonts.rajdhani(fontSize: 9, letterSpacing: 2, color: Rg.muted)),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            text: camNear ? '${widget.distanceM!}' : '—',
                            children: [
                              if (camNear)
                                TextSpan(
                                  text: ' m',
                                  style: GoogleFonts.rajdhani(fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                            ],
                          ),
                          style: GoogleFonts.rajdhani(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: camNear ? Rg.cyan : Rg.muted,
                            height: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 336,
              height: 336,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Rg.dial,
                  shape: BoxShape.circle,
                  boxShadow: widget.pulseToken > 0
                      ? [BoxShadow(color: Rg.alert.withValues(alpha: 0.28), blurRadius: 18, spreadRadius: 2)]
                      : null,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(336, 336),
                      painter: _GaugePainter(
                        speed: _display,
                        limit: widget.limitKph?.toDouble(),
                        camNear: camNear,
                        color: color,
                        light: Rg.isLight,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$shown',
                          style: GoogleFonts.rajdhani(
                            fontSize: 80,
                            fontWeight: FontWeight.w700,
                            height: 0.8,
                            letterSpacing: -1.5,
                            color: Rg.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'km/h',
                          style: GoogleFonts.rajdhani(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2.2,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: _RideClock(),
            ),
          ],
        ),
        Positioned(
          top: 108,
          right: 16,
          child: SizedBox(
            width: 32,
            height: 14,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(4, (i) {
                const heights = [5.0, 8.0, 11.0, 14.0];
                return Container(
                  width: 3,
                  height: heights[i],
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    color: i < widget.gpsBars ? Rg.cyan : Rg.gpsOff,
                    borderRadius: BorderRadius.circular(1),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.speed,
    required this.limit,
    required this.camNear,
    required this.color,
    required this.light,
  });

  final double speed;
  final double? limit;
  final bool camNear;
  final Color color;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width / 2 - 14;
    final needle = _angleForSpeed(speed);
    final limitAngle = camNear && limit != null ? _angleForSpeed(limit!) : null;

    final track = Paint()
      ..color = Rg.track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    _arc(canvas, cx, cy, r, -_sweep, _sweep, track);

    if (limitAngle != null) {
      final danger = Paint()
        ..color = Rg.dangerTrack
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round;
      _arc(canvas, cx, cy, r, limitAngle, _sweep, danger);
    }

    final glow = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    _arc(canvas, cx, cy, r, -_sweep, needle, glow);
    final progress = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    _arc(canvas, cx, cy, r, -_sweep, needle, progress);

    for (var v = 0.0; v <= _maxSpeed; v += _minorStep) {
      if (v % _tickStep == 0) continue;
      final a = _angleForSpeed(v);
      final p0 = _polar(cx, cy, r - 12, a);
      final p1 = _polar(cx, cy, r - 8, a);
      final lit = v <= speed;
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = (lit ? color : Rg.tickDim).withValues(alpha: lit ? 0.75 : 0.55)
          ..strokeWidth = 1.4,
      );
    }

    final tp = TextPainter(textAlign: TextAlign.center, textDirection: ui.TextDirection.ltr);
    for (var v = 0.0; v <= _maxSpeed; v += _tickStep) {
      final a = _angleForSpeed(v);
      final p0 = _polar(cx, cy, r - 17, a);
      final p1 = _polar(cx, cy, r - 6, a);
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = Rg.tick
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
      final lp = _polar(cx, cy, r - 28, a);
      tp.text = TextSpan(
        text: '${v.toInt()}',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Rg.label),
      );
      tp.layout();
      tp.paint(canvas, Offset(lp.dx - tp.width / 2, lp.dy - tp.height / 2));
    }

    if (limitAngle != null) {
      final p0 = _polar(cx, cy, r - 20, limitAngle);
      final p1 = _polar(cx, cy, r + 7, limitAngle);
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = Rg.alert
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }

    final tip = _polar(cx, cy, r, needle);
    canvas.drawCircle(tip, 6, Paint()..color = color..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(tip, 6, Paint()..color = color);

    canvas.drawCircle(
      Offset(cx, cy),
      78,
      Paint()
        ..color = const Color(0xFF1C222A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  void _arc(Canvas canvas, double cx, double cy, double r, double a0, double a1, Paint paint) {
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      _toRad(a0),
      _toRad(a1) - _toRad(a0),
      false,
      paint,
    );
  }

  double _toRad(double deg) => (deg - 90) * math.pi / 180;

  Offset _polar(double cx, double cy, double r, double deg) {
    final a = _toRad(deg);
    return Offset(cx + r * math.cos(a), cy + r * math.sin(a));
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) {
    return old.speed != speed || old.limit != limit || old.camNear != camNear || old.color != color || old.light != light;
  }
}

class _RideClock extends StatefulWidget {
  const _RideClock();

  @override
  State<_RideClock> createState() => _RideClockState();
}

class _RideClockState extends State<_RideClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DateTime.now();
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return Text(
      '$h:$m',
      style: GoogleFonts.rajdhani(
        fontSize: 42,
        fontWeight: FontWeight.w600,
        letterSpacing: 2,
        color: Rg.text,
      ),
    );
  }
}
