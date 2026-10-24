import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Big-number HUD from the uploaded speedometer reference.
/// Black field, clock, speed, a 0–200 bar, and a round button dock.
class DigitsHud extends StatelessWidget {
  const DigitsHud({
    super.key,
    required this.speedKmh,
    required this.cameraCount,
    required this.overLimit,
    required this.status,
    required this.waiting,
    this.limitLine,
    required this.menuEnabled,
    required this.floatOn,
    required this.onSettings,
    required this.onFloat,
    required this.onMore,
    required this.onStop,
    this.ask,
  });

  final int speedKmh;
  final int cameraCount;
  final bool overLimit;
  final String status;
  final bool waiting;
  final String? limitLine;
  final bool menuEnabled;
  final bool floatOn;
  final VoidCallback onSettings;
  final VoidCallback onFloat;
  final VoidCallback onMore;
  final VoidCallback onStop;
  final Widget? ask;

  static const _ink = Color(0xFFF2F5F8);
  static const _muted = Color(0xFF8E9AAB);
  static const _clock = Color(0xFFC9D2DD);
  static const _accent = Color(0xFF4CC9F0);
  static const _alert = Color(0xFFFF8A8E);
  static const _amber = Color(0xFFF5C65A);
  static const _amberDot = Color(0xFFF5B52A);

  @override
  Widget build(BuildContext context) {
    final accent = overLimit ? _alert : _accent;
    final speed = speedKmh < 0 ? 0 : speedKmh;
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          children: [
            Row(
              children: [
                const _Shield(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ROADGUARD TW',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.barlowSemiCondensed(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                          height: 20 / 18,
                          letterSpacing: 0.7,
                          color: _ink,
                        ),
                      ),
                      Text(
                        cameraCount > 0 ? '$cameraCount cameras' : 'Loading cameras…',
                        style: GoogleFonts.inter(fontSize: 12, height: 16 / 12, color: _muted),
                      ),
                    ],
                  ),
                ),
                const _Clock(),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final speedBox = (constraints.maxHeight - 168).clamp(64.0, 200.0);
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: speedBox,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _CalmNumber(speed: speed, color: overLimit ? _alert : _ink),
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(
                    'KM/H',
                    style: GoogleFonts.barlowSemiCondensed(
                      fontWeight: FontWeight.w600,
                      fontSize: 20,
                      letterSpacing: 8,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 36),
                  _SpeedBars(speedKmh: speed, accent: accent),
                  const SizedBox(height: 28),
                  if (waiting)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const _PulseDot(),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            status,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: _amber),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      status,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.notoSansTc(fontSize: 14, fontWeight: FontWeight.w500, color: _muted),
                    ),
                  if (limitLine != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      limitLine!,
                      style: GoogleFonts.notoSansTc(fontSize: 13, color: _muted),
                    ),
                  ],
                    ],
                  );
                },
              ),
            ),
            if (ask != null) ...[
              ask!,
              const SizedBox(height: 12),
            ],
            _Dock(
              floatOn: floatOn,
              menuEnabled: menuEnabled,
              onSettings: onSettings,
              onFloat: onFloat,
              onMore: onMore,
              onStop: onStop,
            ),
          ],
        ),
      ),
    );
  }
}

class _CalmNumber extends StatefulWidget {
  const _CalmNumber({required this.speed, required this.color});
  final int speed;
  final Color color;

  @override
  State<_CalmNumber> createState() => _CalmNumberState();
}

class _CalmNumberState extends State<_CalmNumber> {
  late int _shown;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _shown = widget.speed;
    _kick();
  }

  @override
  void didUpdateWidget(covariant _CalmNumber old) {
    super.didUpdateWidget(old);
    if (old.speed != widget.speed) _kick();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _kick() {
    _timer?.cancel();
    if (_shown == widget.speed) return;
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (!mounted || _shown == widget.speed) {
        _timer?.cancel();
        return;
      }
      setState(() => _shown += _shown == 0 ? widget.speed - _shown : (_shown < widget.speed ? 1 : -1));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      '$_shown',
      style: GoogleFonts.barlowSemiCondensed(
        fontWeight: FontWeight.w700,
        fontSize: 220,
        height: 0.85,
        letterSpacing: -4,
        color: widget.color,
      ),
    );
  }
}

class _Clock extends StatefulWidget {
  const _Clock();

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late Timer _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = _now.hour.toString().padLeft(2, '0');
    final m = _now.minute.toString().padLeft(2, '0');
    return Text(
      '$h:$m',
      style: GoogleFonts.barlowSemiCondensed(
        fontWeight: FontWeight.w600,
        fontSize: 34,
        height: 1,
        letterSpacing: 1.2,
        color: DigitsHud._clock,
      ),
    );
  }
}

class _SpeedBars extends StatelessWidget {
  const _SpeedBars({required this.speedKmh, required this.accent});
  final int speedKmh;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const n = 40;
    final lit = speedKmh <= 0 ? 1 : (speedKmh / 200 * n).clamp(1, n).round();
    return Column(
      children: [
        SizedBox(
          height: 34,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 2),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: i < lit ? accent : const Color(0xFF18212C),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: SizedBox(height: 10 + (i / (n - 1)) * 19.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final label in const ['0', '100', '200'])
              Text(
                label,
                style: GoogleFonts.barlowSemiCondensed(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: DigitsHud._muted,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _tick;

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.3).animate(_tick),
      child: Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(color: DigitsHud._amberDot, shape: BoxShape.circle),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({
    required this.floatOn,
    required this.menuEnabled,
    required this.onSettings,
    required this.onFloat,
    required this.onMore,
    required this.onStop,
  });

  final bool floatOn;
  final bool menuEnabled;
  final VoidCallback onSettings;
  final VoidCallback onFloat;
  final VoidCallback onMore;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F15),
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: const Color(0xFF1B2430)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _RoundButton(
            label: 'Settings',
            onTap: onSettings,
            icon: const Icon(Icons.tune, size: 22, color: Color(0xFFE3E9F0)),
          ),
          _RoundButton(
            label: 'Mini view',
            onTap: onFloat,
            icon: Icon(Icons.picture_in_picture_alt_outlined, size: 22, color: floatOn ? DigitsHud._accent : const Color(0xFFE3E9F0)),
          ),
          _RoundButton(
            label: 'More options',
            onTap: menuEnabled ? onMore : null,
            icon: Icon(Icons.more_horiz, size: 22, color: menuEnabled ? const Color(0xFFE3E9F0) : const Color(0xFF5B6472)),
          ),
          _RoundButton(
            label: 'Stop and exit',
            onTap: onStop,
            danger: true,
            icon: const Icon(Icons.power_settings_new, size: 22, color: Color(0xFFFF8A8E)),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.label, required this.icon, required this.onTap, this.danger = false});
  final String label;
  final Widget icon;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: danger ? const Color(0xFF2A1416) : const Color(0xFF0F151D),
        shape: CircleBorder(
          side: BorderSide(color: danger ? const Color(0xFF5A2428) : const Color(0xFF202B38)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 52, height: 52, child: Center(child: icon)),
        ),
      ),
    );
  }
}

class _Shield extends StatelessWidget {
  const _Shield();

  @override
  Widget build(BuildContext context) {
    return const Icon(Icons.shield_outlined, size: 26, color: DigitsHud._accent);
  }
}

String digitsStatus({
  required bool live,
  required String? error,
  required String? road,
  required bool lowConfidence,
  required bool hasCamera,
}) {
  if (!live) return (error == null || error == 'Getting location…') ? 'Getting GPS location…' : error;
  if (hasCamera) {
    final name = (road == null || road.isEmpty) ? 'Camera' : road;
    return lowConfidence ? '$name · heading unknown' : name;
  }
  return 'No camera ahead';
}
