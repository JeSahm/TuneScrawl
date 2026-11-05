import 'package:flutter/material.dart';

/// TuneScrawl's colours: the Aero mock-up (docs/design/tunescrawl-ui.html), sky blue glass,
/// glossy aqua, record red and fresh green. One light palette: the glass
/// and sky look is a light design by nature.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.sheet,
    required this.rule,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.clef,
    required this.staffInk,
    required this.action,
    required this.record,
    required this.go,
    required this.hair,
    required this.doubt,
  });

  final Color paper, sheet, rule, ink, inkSoft, action, record, hair;

  /// Field labels and quiet captions.
  final Color muted;

  /// Clef and stems.
  final Color clef;

  /// Barlines and ledger lines.
  final Color staffInk;

  /// Fresh green: the note just heard, the playhead, "all good" lights.
  final Color go;

  /// Marks bars the transcription isn't sure of (Story 6): amber, so it
  /// reads as "check this", not as an error.
  final Color doubt;

  static const light = Palette(
    paper: Color(0xFF8FD6F6),
    sheet: Color(0xFFF1F9FD),
    rule: Color(0xFFA9C8D9),
    ink: Color(0xFF0F3B57),
    inkSoft: Color(0xFF2F5A73),
    muted: Color(0xFF3B6680),
    clef: Color(0xFF14516F),
    staffInk: Color(0xFF6F95AB),
    action: Color(0xFF0F6FA8),
    record: Color(0xFFE0291A),
    go: Color(0xFF3F9A1F),
    hair: Color(0xFFB6D3E3),
    doubt: Color(0xFFB06A00),
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  /// Glossy pill buttons everywhere: aqua for the main action of a panel
  /// (FilledButton), silver for the rest (OutlinedButton).
  ThemeData toTheme() {
    Widget gloss(List<Color> colors, Color border, Widget? child, Set<WidgetState> states) {
      final hover = states.contains(WidgetState.hovered) || states.contains(WidgetState.focused);
      final down = states.contains(WidgetState.pressed);
      final off = states.contains(WidgetState.disabled);
      return Opacity(
        opacity: off ? 0.5 : 1,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: StadiumBorder(side: BorderSide(color: hover ? const Color(0xFF3B9BD0) : border)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: down ? [for (final c in colors) Color.lerp(c, Colors.black, 0.06)!] : colors,
              stops: const [0, 0.48, 0.52, 1],
            ),
            shadows: const [BoxShadow(color: Color(0x40003250), blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: child,
        ),
      );
    }

    const silver = [Color(0xFFFFFFFF), Color(0xFFE6F0F6), Color(0xFFCDDDE8), Color(0xFFE9F3F8)];
    const silverHover = [Color(0xFFFFFFFF), Color(0xFFD9EEFA), Color(0xFFB3DCF3), Color(0xFFD6EFFB)];
    const aqua = [Color(0xFFB4EFFF), Color(0xFF4CC0F2), Color(0xFF1C9BDC), Color(0xFF58D0F8)];
    const shape = StadiumBorder();
    const pad = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
    const label = TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w700);

    return ThemeData(
      brightness: Brightness.light,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: action,
        primary: action,
        surface: sheet,
        onSurface: ink,
        error: record,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(shape),
          side: const WidgetStatePropertyAll(BorderSide.none),
          padding: const WidgetStatePropertyAll(pad),
          textStyle: const WidgetStatePropertyAll(label),
          foregroundColor: const WidgetStatePropertyAll(Color(0xFF123F58)),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          backgroundBuilder: (context, states, child) => gloss(
            states.contains(WidgetState.hovered) ? silverHover : silver,
            const Color(0xFF86A9BD),
            child,
            states,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(shape),
          padding: const WidgetStatePropertyAll(pad),
          textStyle: const WidgetStatePropertyAll(label),
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: const WidgetStatePropertyAll(Colors.white),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          backgroundBuilder: (context, states, child) => gloss(aqua, const Color(0xFF1A7FB3), child, states),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: action, textStyle: label, shape: shape),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: const Color(0xFFBDE5F9),
        side: const BorderSide(color: Color(0xFFA9C8D9)),
        labelStyle: TextStyle(fontFamily: 'Roboto', color: ink, fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF0F4A6E), Color(0xFF08293F)]),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF04202F)),
        ),
        textStyle: const TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: 13, height: 1.4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      dialogTheme: DialogThemeData(backgroundColor: sheet),
      extensions: [this],
    );
  }

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : (other ?? this);
}
