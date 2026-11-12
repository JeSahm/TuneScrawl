import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../transcription/transcriber.dart';
import 'palette.dart';
import 'staff_painter.dart';

/// The pieces of the Aero design: a sky behind everything, a glass window,
/// glass panels, the red record orb, the "now hearing" readout and the
/// level meter. Ported from the Aero mock-up, docs/design/tunescrawl-ui.html.

/// Light, airy text: the design's large headings.
TextStyle aeroHeading(BuildContext context, {double size = 30}) => TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      fontWeight: FontWeight.w300,
      height: 1.1,
      color: Palette.of(context).ink,
      shadows: const [Shadow(color: Colors.white, offset: Offset(0, 1))],
    );

/// Small capitals over a value, like "TEMPO" or "EXPORT".
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1,
          color: Palette.of(context).muted,
        ),
      );
}

/// The sky: a blue-to-green gradient, two green hills and slowly drifting
/// bubbles. Still when the person has asked for reduced motion.
class AeroBackdrop extends StatefulWidget {
  const AeroBackdrop({super.key, required this.child});
  final Widget child;

  @override
  State<AeroBackdrop> createState() => _AeroBackdropState();
}

class _AeroBackdropState extends State<AeroBackdrop> with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bubble(double size, {double? left, double? right, required double top, bool green = false, double phase = 0}) {
      return Positioned(
        left: left,
        right: right,
        top: top,
        child: AnimatedBuilder(
          animation: _drift,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -14 * Curves.easeInOut.transform(((_drift.value + phase) % 1))),
            child: child,
          ),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xCCFFFFFF)),
              gradient: RadialGradient(
                center: const Alignment(-0.36, -0.44),
                colors: [
                  const Color(0xF2FFFFFF),
                  const Color(0x40FFFFFF),
                  green ? const Color(0x4D96E6AA) : const Color(0x4078D2F5),
                  const Color(0x99FFFFFF),
                ],
                stops: const [0, 0.35, 0.7, 1],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3FB0EC), Color(0xFF8FD6F6), Color(0xFFD6F1FF), Color(0xFFB9ECC0), Color(0xFF8FD37A)],
          stops: [0, 0.4, 0.68, 0.9, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, box) => Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(-0.64, -1),
                              radius: 0.9,
                              colors: [Color(0xF2FFFFFF), Color(0x00FFFFFF)],
                            ),
                          ),
                        ),
                      ),
                      _hill(left: -300, bottom: -330, light: const Color(0xFF9BE37F), mid: const Color(0xFF4FAE43), dark: const Color(0xFF388F33)),
                      _hill(right: -360, bottom: -380, light: const Color(0xFFB4EE8C), mid: const Color(0xFF62BB4B), dark: const Color(0xFF3E9A37)),
                      bubble(120, left: 24, top: 140),
                      bubble(84, right: 16, top: 80, phase: 0.3),
                      bubble(150, right: 30, top: math.min(520, box.maxHeight - 160), phase: 0.6),
                      bubble(64, left: 10, top: math.min(640, box.maxHeight - 70), green: true, phase: 0.15),
                    ],
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }

  static Widget _hill({double? left, double? right, required double bottom, required Color light, required Color mid, required Color dark}) =>
      Positioned(
        left: left,
        right: right,
        bottom: bottom,
        child: Container(
          width: 1300,
          height: 520,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(Radius.elliptical(650, 260)),
            gradient: RadialGradient(center: const Alignment(0, -0.6), radius: 0.8, colors: [light, mid, dark], stops: const [0, 0.7, 1]),
          ),
        ),
      );
}

/// The app window: frosted glass with a glossy title bar and a status bar.
class AeroWindow extends StatelessWidget {
  const AeroWindow({super.key, required this.title, required this.child, required this.status});

  final String title;
  final Widget child;
  final Widget status;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(color: Color(0x73145A8C), spreadRadius: 1),
          BoxShadow(color: Color(0x730A466E), blurRadius: 48, offset: Offset(0, 18)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x8CE1F6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xD9FFFFFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 42,
                  padding: const EdgeInsets.only(left: 14),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFD4F1FF), Color(0xFF98D9F7), Color(0xFF6EC6EE), Color(0xFFA3E0F8)],
                      stops: [0, 0.46, 0.5, 1],
                    ),
                    border: Border(bottom: BorderSide(color: Color(0xFF4A9CC7))),
                  ),
                  child: Row(
                    children: [
                      const _AppOrb(),
                      const SizedBox(width: 10),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0B3550),
                          shadows: [Shadow(color: Colors.white, blurRadius: 8), Shadow(color: Colors.white, blurRadius: 2)],
                        ),
                      ),
                    ],
                  ),
                ),
                child,
                Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFEAF6FC), Color(0xFFC9E3F1)],
                    ),
                    border: Border(top: BorderSide(color: c.staffInk.withValues(alpha: 0.6))),
                  ),
                  child: DefaultTextStyle.merge(style: TextStyle(fontSize: 13, color: c.inkSoft), child: status),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppOrb extends StatelessWidget {
  const _AppOrb();

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF0C5E91)),
          gradient: const RadialGradient(center: Alignment(0, 0.4), colors: [Color(0xFF5FD0FF), Color(0xFF1479B8)]),
          boxShadow: const [BoxShadow(color: Color(0x80003250), blurRadius: 2, offset: Offset(0, 1))],
        ),
        child: const _Gloss(top: 1, height: 9, inset: 3),
      );
}

/// The white shine across the top half of a glossy round thing.
class _Gloss extends StatelessWidget {
  const _Gloss({required this.top, required this.height, required this.inset});
  final double top, height, inset;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(inset, top, inset, 0),
          child: Container(
            height: height,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.elliptical(100, 50)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xF2FFFFFF), Color(0x14FFFFFF)],
              ),
            ),
          ),
        ),
      );
}

/// A frosted panel inside the window.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.padding = const EdgeInsets.all(22)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  static BoxDecoration get decoration => BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xE6FFFFFF)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xB3FFFFFF), Color(0x8CD7F0FC)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x40145078), blurRadius: 12, offset: Offset(0, 3))],
      );

  @override
  Widget build(BuildContext context) => Container(padding: padding, decoration: decoration, child: child);
}

/// The sheet-music card: white paper with a soft blue edge.
BoxDecoration scoreCardDecoration() => BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0xFF7FA8BF)),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFFFF), Color(0xFFF1F9FD)],
      ),
      boxShadow: const [BoxShadow(color: Color(0x47145078), blurRadius: 14, offset: Offset(0, 4))],
    );

/// A silver pill holding a short status, like "Ready when you are".
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.text, this.live = false});
  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: const ShapeDecoration(
          shape: StadiumBorder(side: BorderSide(color: Color(0xFF86A9BD))),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFE6F0F6), Color(0xFFCDDDE8), Color(0xFFE9F3F8)],
            stops: [0, 0.48, 0.52, 1],
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (live) ...[const Led(color: Color(0xFFE0291A)), const SizedBox(width: 8)],
            Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF123F58))),
          ],
        ),
      ),
    );
  }
}

/// A small glowing light.
class Led extends StatelessWidget {
  const Led({super.key, required this.color, this.size = 11});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.3, -0.4),
            colors: [Color.lerp(color, Colors.white, 0.65)!, color],
            stops: const [0, 0.7],
          ),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.8), blurRadius: 6)],
        ),
      );
}

/// The big red glass record button. Pulses a ring while recording.
class RecordOrb extends StatefulWidget {
  const RecordOrb({super.key, required this.recording, required this.onPressed, required this.label});

  final bool recording;
  final VoidCallback onPressed;
  final String label;

  @override
  State<RecordOrb> createState() => _RecordOrbState();
}

class _RecordOrbState extends State<RecordOrb> with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  bool _hover = false;

  @override
  void didUpdateWidget(RecordOrb old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.recording && !still) {
      if (!_ring.isAnimating) _ring.repeat();
    } else {
      _ring
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _ring,
        builder: (context, child) => Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              if (widget.recording)
                BoxShadow(
                  color: const Color(0xFFE53B2C).withValues(alpha: 0.55 * (1 - _ring.value)),
                  spreadRadius: 26 * _ring.value,
                ),
            ],
          ),
          child: child,
        ),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: AnimatedScale(
            scale: _hover ? 1.04 : 1,
            duration: const Duration(milliseconds: 150),
            // The orb is painted by a DecoratedBox outside the Material, not by
            // Ink on it: Ink is clipped to the Material's square bounds, which
            // cut the soft shadow off into a visible box around the orb.
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                gradient: const RadialGradient(
                  center: Alignment(0, 0.7),
                  colors: [Color(0xFFFF7A68), Color(0xFFE0291A), Color(0xFF8D0F05)],
                  stops: [0, 0.5, 1],
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0xFF9BC3D8), spreadRadius: 2),
                  BoxShadow(color: Color(0x736E0F05), blurRadius: 16, offset: Offset(0, 8)),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('record-button'),
                  customBorder: const CircleBorder(),
                  onTap: widget.onPressed,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Positioned.fill(child: _Gloss(top: 5, height: 58, inset: 14)),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: widget.recording ? 34 : 40,
                        height: widget.recording ? 34 : 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(widget.recording ? 6 : 20),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.white, Color(0xFFF4D4CF)],
                          ),
                          boxShadow: const [BoxShadow(color: Color(0x805A0A00), blurRadius: 4, offset: Offset(0, 2))],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the microphone is hearing right now: note name and a tuner needle.
/// [midi] is the pitch heard, as a fractional MIDI note, or null for none.
class Readout extends StatelessWidget {
  const Readout({super.key, required this.midi, required this.recording, required this.finished});

  final double? midi;
  final bool recording, finished;

  static const _names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  /// e.g. "E4" for MIDI 64.
  static String nameOf(int midi) => '${_names[midi % 12]}${midi ~/ 12 - 1}';

  /// How far off the nearest note, in cents, -50 to 50.
  static int centsOf(double midi) => ((midi - midi.round()) * 100).round();

  /// "In tune", "+12¢ sharp" or "−8¢ flat".
  static String tuning(int cents) =>
      cents.abs() <= 10 ? 'In tune' : (cents > 0 ? '+$cents¢ sharp' : '−${cents.abs()}¢ flat');

  @override
  Widget build(BuildContext context) {
    final live = recording && midi != null;
    final cents = live ? centsOf(midi!) : 0;
    final caption = recording
        ? (live ? tuning(cents) : 'Listening…')
        : finished
            ? 'Recording finished'
            : 'Waiting for a note';
    const glow = Color(0xFFAEF0FF);
    return Semantics(
      label: 'Now hearing: ${live ? '${nameOf(midi!.round())}, $caption' : caption}',
      excludeSemantics: true,
      child: Container(
        key: const Key('readout'),
        width: 190,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF04202F)),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F4A6E), Color(0xFF08293F)],
          ),
          boxShadow: const [BoxShadow(color: Color(0xCCFFFFFF), offset: Offset(0, 1))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('NOW HEARING',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1, color: Color(0xFF8FD3F5))),
            const SizedBox(height: 4),
            Text(
              live ? nameOf(midi!.round()) : '—',
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w300,
                height: 1,
                color: live ? glow : const Color(0xFF4A7D96),
                shadows: live ? const [Shadow(color: Color(0xFF38D0FF), blurRadius: 14)] : null,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 150,
              height: 14,
              child: Stack(
                children: [
                  Positioned(left: 0, right: 0, top: 6, child: Container(height: 2, color: const Color(0xFF2B6A8C))),
                  Positioned(left: 74, top: 0, child: Container(width: 2, height: 14, color: const Color(0xFF8FD3F5))),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.ease,
                    left: 70 + cents * 1.4,
                    top: 2,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: live ? glow : const Color(0xFF4A7D96),
                        boxShadow: live ? const [BoxShadow(color: Color(0xFF38D0FF), blurRadius: 8)] : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(caption, key: const Key('readout-caption'), style: const TextStyle(fontSize: 13, color: Color(0xFF8FD3F5))),
          ],
        ),
      ),
    );
  }
}

/// A row of level bars: the take's loudness. Green and moving while
/// recording, white-blue for a finished take, flat when idle.
class LevelMeter extends StatelessWidget {
  const LevelMeter({super.key, required this.levels, required this.live});

  static const int bars = 48;

  /// 0 to 1 for each bar; empty for idle.
  final List<double> levels;
  final bool live;

  /// [rms] loudness values spread into [bars] bars, each the loudest of its
  /// share, on a square-root scale so quiet singing still shows.
  static List<double> fromRms(List<double> rms) {
    if (rms.isEmpty) return const [];
    return [
      for (var b = 0; b < bars; b++)
        () {
          final from = b * rms.length ~/ bars, to = math.max(from + 1, (b + 1) * rms.length ~/ bars);
          final peak = rms.sublist(math.min(from, rms.length - 1), math.min(to, rms.length)).reduce(math.max);
          return math.sqrt((peak / 0.25).clamp(0.0, 1.0));
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 72,
        // As many bars as fit at about 9 px each, so they stay visible in a
        // narrow panel. Each shows the loudest of its share of [levels].
        child: LayoutBuilder(
          builder: (context, box) {
            final n = (box.maxWidth / 9).floor().clamp(8, bars);
            double level(int j) {
              final from = j * levels.length ~/ n, to = math.max(from + 1, (j + 1) * levels.length ~/ n);
              return levels.sublist(from, math.min(to, levels.length)).reduce(math.max);
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        height: levels.isEmpty ? 4 : 4 + 64 * level(i),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: levels.isEmpty ? const Color(0xD9FFFFFF) : null,
                          gradient: levels.isEmpty
                              ? null
                              : LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: live
                                      ? const [Color(0xFFD6FFA8), Color(0xFF4FB83A)]
                                      : const [Color(0xFFFFFFFF), Color(0xFF5FB6E0)],
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A tiny staff with a dot per note, for telling ideas apart at a glance.
class MiniStaff extends StatelessWidget {
  const MiniStaff({super.key, required this.pitches, required this.selected});
  final List<int> pitches;
  final bool selected;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(double.infinity, 56), painter: _MiniStaffPainter(pitches, selected));
}

class _MiniStaffPainter extends CustomPainter {
  _MiniStaffPainter(this.pitches, this.selected);
  final List<int> pitches;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = const Color(0xFF9CBCCF);
    for (final y in const [8.0, 16.0, 24.0, 32.0, 40.0]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    if (pitches.isEmpty) return;
    final lo = pitches.reduce(math.min), hi = pitches.reduce(math.max);
    final mid = (lo + hi) / 2;
    final n = math.min(pitches.length, 32);
    final colors = selected
        ? const [Color(0xFFE0FFB8), Color(0xFF5DBB2F), Color(0xFF2A6F12)]
        : const [Color(0xFFB8F0FF), Color(0xFF2A9FD8), Color(0xFF0B4F7C)];
    for (var i = 0; i < n; i++) {
      // One staff step per semitone, centred on the tune's middle pitch.
      final y = (24 - (pitches[i] - mid) * 2.2).clamp(4.0, 48.0);
      final x = (i + 0.5) / n * size.width;
      final r = Rect.fromCenter(center: Offset(x, y), width: 10, height: 8);
      canvas.drawOval(r.shift(const Offset(0, 1)), Paint()..color = const Color(0x66003250));
      canvas.drawOval(r, Paint()..shader = RadialGradient(center: const Alignment(-0.3, -0.4), colors: colors, stops: const [0, 0.45, 1]).createShader(r));
    }
  }

  @override
  bool shouldRepaint(_MiniStaffPainter old) => old.selected != selected || old.pitches != pitches;
}

/// [StaffPainter] in the Aero look.
StaffPainter aeroStaff(
  BuildContext context, {
  required Score? score,
  int? highlight,
  int? newest,
  bool playhead = false,
  int firstBar = 1,
  Set<int> doubtful = const {},
}) {
  final c = Palette.of(context);
  return StaffPainter(
    score: score,
    ink: c.clef,
    inkSoft: c.muted,
    rule: c.rule,
    highlight: highlight,
    newest: newest,
    playhead: playhead,
    accent: c.go,
    firstBar: firstBar,
    doubtful: doubtful,
    doubtColor: c.doubt,
    glossy: true,
    barInk: c.staffInk,
    ruleWidth: 1.6,
  );
}
