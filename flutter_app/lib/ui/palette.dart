import 'package:flutter/material.dart';

/// TuneScrawl's colours, taken from the prototype's app/styles.css:
/// cool paper, printed-blue staff lines, graphite ink, record red.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.sheet,
    required this.rule,
    required this.ink,
    required this.inkSoft,
    required this.action,
    required this.record,
    required this.hair,
    required this.doubt,
  });

  final Color paper, sheet, rule, ink, inkSoft, action, record, hair;

  /// Marks bars the transcription isn't sure of (Story 6): amber, so it
  /// reads as "check this", not as an error.
  final Color doubt;

  static const light = Palette(
    paper: Color(0xFFE9ECF2),
    sheet: Color(0xFFFAFBFD),
    rule: Color(0xFF9FB2D3),
    ink: Color(0xFF26282E),
    inkSoft: Color(0xFF565B69),
    action: Color(0xFF2C4A94),
    record: Color(0xFFCF2E3E),
    hair: Color(0xFFCDD4E1),
    doubt: Color(0xFFA86200),
  );

  static const dark = Palette(
    paper: Color(0xFF161A23),
    sheet: Color(0xFF1E2330),
    rule: Color(0xFF58698C),
    ink: Color(0xFFE2E6EE),
    inkSoft: Color(0xFFA2A9B8),
    action: Color(0xFF93ABE9),
    record: Color(0xFFE4475A),
    hair: Color(0xFF2D3443),
    doubt: Color(0xFFE8A64A),
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  ThemeData toTheme(Brightness brightness) => ThemeData(
        brightness: brightness,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: paper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: action,
          brightness: brightness,
          primary: action,
          surface: sheet,
          onSurface: ink,
          error: record,
        ),
        extensions: [this],
      );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : (other ?? this);
}
