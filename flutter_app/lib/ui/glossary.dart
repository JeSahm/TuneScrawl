import 'package:flutter/material.dart';

import 'palette.dart';

/// Story 7: every music word TuneScrawl shows, and every symbol it draws,
/// in plain language for someone who has never read music.
class Glossary {
  static const Map<String, String> entries = {
    // Words used on screen.
    'bar': 'A short, equal slice of the music, marked off by a vertical line. Here each bar holds '
        'four beats, the four counts you might tap your foot to.',
    'beats a minute': 'How fast the music goes: how many times a minute you’d tap your foot to it. '
        'About 60 is slow and calm; about 120 is a brisk walk.',
    'step': 'A short part of the tune, two bars long, small enough to learn in one go.',
    'key': 'The note the tune feels at home on, where it would sound finished. Major keys tend to '
        'sound bright and settled; minor keys sound darker or sadder.',
    'check': 'TuneScrawl isn’t sure it heard this bar right. Play it back and listen. If a note '
        'sounds wrong, fix it with Edit notes.',
    // Symbols on the staff.
    'staff': 'The five lines music is written on. The higher a note sits on them, the higher it sounds.',
    'treble clef': 'The curly sign at the start. It says the notes sit in a higher range, such as a '
        'singing voice, a guitar melody or a flute.',
    'bass clef': 'The sign at the start with two dots. It says the notes sit in a lower range, such '
        'as a low voice or a bass guitar.',
    'bar number': 'Which bar this is, counting from the start. Useful for saying “the bit in bar 3”.',
    'barline': 'A line marking where one bar ends and the next begins.',
    'final barline': 'A thin line and a thick one together: the end of the music.',
    'sharp': 'The # sign. It raises the note just after it by the smallest step, like moving from a '
        'white piano key to the black key just above it.',
    'flat': 'The sign like a small b. It lowers the note just after it by the smallest step, like moving from a '
        'white piano key to the black key just below it.',
    'natural': 'The sign like a square with two tails. It cancels a sharp or flat, so the note goes back to its plain letter.',
    'key signature': 'The sharps or flats written once, just after the clef. They apply to every note '
        'on that letter, in every bar, so they don’t need writing again each time. Changing it '
        'changes how the notes are written, not how they sound.',
    'note name': 'The note’s letter, A to G. The letters repeat as notes get higher. A # after it '
        'means sharp and a b means flat.',
    'whole note': 'An open oval with no stem: hold it for four beats, a whole bar.',
    'half note': 'An open oval with a stem: hold it for two beats.',
    'dotted half note': 'An open oval with a stem and a dot: hold it for three beats. A dot adds half again.',
    'quarter note': 'A filled oval with a stem: one beat, one tap of your foot.',
    'dotted quarter note': 'A filled oval with a stem and a dot: a beat and a half. A dot adds half again.',
    'eighth note': 'A filled oval with a stem and a flag: half a beat, so two fit in one tap of your foot.',
    'tied note': 'A curved line joining two notes of the same pitch. Sing or play it as one long note '
        'lasting both lengths.',
    'whole rest': 'A small block hanging from a line: stay silent for the whole bar.',
    'half rest': 'A small block sitting on a line: stay silent for two beats.',
    'quarter rest': 'A zigzag sign: stay silent for one beat.',
    'eighth rest': 'A sign like a slanted 7: stay silent for half a beat.',
  };

  /// Shown, never a blank tooltip, when something has no explanation.
  static const String missing = 'TuneScrawl doesn’t have an explanation for this yet.';

  static String explain(String key) => entries[key] ?? missing;
}

/// A music word with a dotted underline; one tap shows what it means.
class Term extends StatelessWidget {
  const Term(this.text, {super.key, String? entry, this.style}) : entry = entry ?? text;

  final String text;

  /// The [Glossary] entry to show, when it differs from [text].
  final String entry;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return Tooltip(
      message: Glossary.explain(entry),
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 8),
      preferBelow: true,
      constraints: const BoxConstraints(maxWidth: 320),
      child: Text(
        text,
        style: (style ?? const TextStyle()).copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: c.inkSoft,
        ),
      ),
    );
  }
}
