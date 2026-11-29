import '../transcription/transcriber.dart';

/// A saved idea: a name and its notation. The audio itself is not kept.
class Tune {
  const Tune({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.score,
    this.interrupted = false,
    this.stepsDone = const {},
    this.step = 0,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final Score score;

  /// Recovered from a recording that never reached stop (Story 5).
  final bool interrupted;

  /// Learning progress (Story 4): the steps marked done, and the step the
  /// user is on, so a return days later picks up at the same place.
  final Set<int> stepsDone;
  final int step;

  Tune copyWith({String? name, Score? score, bool? interrupted, Set<int>? stepsDone, int? step}) => Tune(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        score: score ?? this.score,
        interrupted: interrupted ?? this.interrupted,
        stepsDone: stepsDone ?? this.stepsDone,
        step: step ?? this.step,
      );

  /// The name a new idea gets, e.g. "Idea from Oct 26, 3:12 PM".
  static String defaultName(DateTime t) => 'Idea from ${timeLabel(t)}';

  /// e.g. "Oct 26, 3:12 PM".
  static String timeLabel(DateTime t) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '${months[t.month - 1]} ${t.day}, $h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'score': scoreToJson(score),
        'interrupted': interrupted,
        'stepsDone': stepsDone.toList()..sort(),
        'step': step,
      };

  /// Ideas saved before drafts and steps existed have none of those fields.
  static Tune fromJson(Map<String, Object?> j) => Tune(
        id: j['id']! as String,
        name: j['name']! as String,
        createdAt: DateTime.parse(j['createdAt']! as String),
        score: scoreFromJson((j['score']! as Map).cast<String, Object?>()),
        interrupted: j['interrupted'] as bool? ?? false,
        stepsDone: {for (final s in j['stepsDone'] as List? ?? const []) (s as num).toInt()},
        step: (j['step'] as num?)?.toInt() ?? 0,
      );
}

Map<String, Object?> scoreToJson(Score s) => {
      'bpm': s.bpm,
      'unitSeconds': s.unitSeconds,
      'clef': s.clef.name,
      'noteCount': s.noteCount,
      'fifths': s.fifths,
      'events': [
        for (final e in s.events)
          {'kind': e.kind.name, 'midi': e.midi, 'units': e.units, 'at': e.at, 'tie': e.tie, 'confidence': e.confidence},
      ],
    };

Score scoreFromJson(Map<String, Object?> j) => Score(
      bpm: (j['bpm']! as num).toInt(),
      unitSeconds: (j['unitSeconds']! as num).toDouble(),
      clef: Clef.values.byName(j['clef']! as String),
      noteCount: (j['noteCount']! as num).toInt(),
      // Tunes saved before key signatures were editable have none.
      fifths: (j['fifths'] as num?)?.toInt() ?? 0,
      events: [
        for (final raw in j['events']! as List)
          () {
            final e = (raw as Map).cast<String, Object?>();
            return ScoreEvent(
              kind: EventKind.values.byName(e['kind']! as String),
              midi: (e['midi'] as num?)?.toInt(),
              units: (e['units']! as num).toInt(),
              at: (e['at']! as num).toInt(),
              tie: e['tie']! as bool,
              // Tunes saved before Story 6 carry no confidence: treat them as sure.
              confidence: (e['confidence'] as num?)?.toDouble() ?? 1,
            );
          }(),
      ],
    );
