import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app must run fully offline and call no backend or web API
/// (docs/decisions/03-architecture.md). These checks fail the build if
/// networking code or a networking package ever slips in.
void main() {
  final sources = Directory('../src/lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  final forbidden = <String, RegExp>{
    'an HTTP package': RegExp(r'''import\s+['"]package:(http|dio|chopper|retrofit|graphql)'''),
    'Firebase or another cloud SDK': RegExp(r'''import\s+['"]package:(firebase|cloud_|supabase|amplify|appwrite)'''),
    'dart:io networking': RegExp(r'\b(HttpClient|Socket|RawSocket|WebSocket)\b'),
    'browser fetch / XHR / sockets / beacons':
        RegExp(r'\b(fetch|XMLHttpRequest|WebSocket|EventSource|sendBeacon|RTCPeerConnection)\b'),
    'a remote URL': RegExp(r'''['"]https?://'''),
  };

  test('lib/ has Dart sources to check', () => expect(sources, isNotEmpty));

  for (final entry in forbidden.entries) {
    test('lib/ uses no ${entry.key}', () {
      final hits = [
        for (final f in sources)
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (!line.trimLeft().startsWith('//') && entry.value.hasMatch(line)) '${f.path}:${i + 1}: ${line.trim()}',
      ];
      expect(hits, isEmpty);
    });
  }

  test('pubspec.yaml depends only on Flutter and Dart\'s browser bindings', () {
    final lines = File('../src/pubspec.yaml').readAsLinesSync();
    final start = lines.indexWhere((l) => l.trimRight() == 'dependencies:');
    final names = <String>[];
    for (final line in lines.skip(start + 1)) {
      if (line.isNotEmpty && !line.startsWith(' ') && !line.startsWith('#')) break;
      final m = RegExp(r'^  ([a-z_][a-z0-9_]*):').firstMatch(line);
      if (m != null) names.add(m.group(1)!);
    }
    expect(names, unorderedEquals(['flutter', 'web']));
  });

  test('the web shell loads nothing from outside the app', () {
    for (final path in ['../src/web/index.html', '../src/web/flutter_bootstrap.js']) {
      final text = File(path).readAsStringSync();
      expect(RegExp(r'''(src|href)\s*=\s*['"]https?://''').hasMatch(text), isFalse, reason: path);
    }
  });
}
