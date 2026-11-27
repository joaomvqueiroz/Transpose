import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'player_chord_sheet.dart';

// ---------------------------------------------------------------------------
// The key a chord sheet is in ("Tom: G"), read from its chords.
// ---------------------------------------------------------------------------

/// A sheet's key: [root] 0–11 (C = 0) and whether it is minor.
@immutable
class ChordSheetKey {
  const ChordSheetKey(this.root, {required this.minor, this.stated = false});

  final int root;
  final bool minor;

  /// Written in the sheet itself ("Tom: G"), not worked out from its chords.
  final bool stated;

  /// The same key moved by [semitones] (the sheet's ± tone buttons).
  ChordSheetKey transposed(int semitones) => ChordSheetKey(
    (root + semitones) % 12 < 0
        ? (root + semitones) % 12 + 12
        : (root + semitones) % 12,
    minor: minor,
    stated: stated,
  );

  /// As a chord is written in a cifra: "G", "Em", "Bb", "F#m".
  String get name => '${_keyRootNames(minor)[root]}${minor ? 'm' : ''}';

  /// In words: "Sol maior", "Mi menor".
  String get spokenName =>
      '${_solfege[root](minor)} ${minor ? 'menor' : 'maior'}';

  @override
  bool operator ==(Object other) =>
      other is ChordSheetKey && other.root == root && other.minor == minor;

  @override
  int get hashCode => Object.hash(root, minor);

  @override
  String toString() => name;
}

// Keys are spelled as musicians write them: F, Bb, Eb… use flats; G, D, A…
// sharps. Minor keys follow their relative major (Dm like F, Bm like D).
const _majorKeyNames = [
  'C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B', //
];
const _minorKeyNames = [
  'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B', //
];
List<String> _keyRootNames(bool minor) =>
    minor ? _minorKeyNames : _majorKeyNames;

final List<String Function(bool)> _solfege = [
  (_) => 'Dó',
  (minor) => minor ? 'Dó sustenido' : 'Ré bemol',
  (_) => 'Ré',
  (_) => 'Mi bemol',
  (_) => 'Mi',
  (_) => 'Fá',
  (_) => 'Fá sustenido',
  (_) => 'Sol',
  (minor) => minor ? 'Sol sustenido' : 'Lá bemol',
  (_) => 'Lá',
  (_) => 'Si bemol',
  (_) => 'Si',
];

enum _Quality { major, minor, diminished, other }

_Quality _qualityOf(String extensions) {
  final e = extensions.replaceAll(' ', '');
  if (RegExp(r'^(dim|°|º|ø)').hasMatch(e) ||
      RegExp(r'^m7?\(?[b♭-]5').hasMatch(e)) {
    return _Quality.diminished;
  }
  if (RegExp(r'^(m(?!aj)|min|-)').hasMatch(e)) return _Quality.minor;
  if (RegExp(r'^(sus|aug|\+)').hasMatch(e)) return _Quality.other;
  return _Quality.major;
}

/// Degrees of a major key (semitones above the tonic) and the chord quality
/// each one has; minor keys use the natural minor, with the major V and the
/// diminished vii of the harmonic minor also counted as in the key.
const _majorDegrees = <int, List<_Quality>>{
  0: [_Quality.major],
  2: [_Quality.minor],
  4: [_Quality.minor],
  5: [_Quality.major],
  7: [_Quality.major],
  9: [_Quality.minor],
  11: [_Quality.diminished],
};
const _minorDegrees = <int, List<_Quality>>{
  0: [_Quality.minor],
  2: [_Quality.diminished],
  3: [_Quality.major],
  5: [_Quality.minor],
  7: [_Quality.minor, _Quality.major],
  8: [_Quality.major],
  10: [_Quality.major],
  11: [_Quality.diminished],
};

final _statedKey = RegExp(
  r'^\s*tom\s*[:：]\s*([A-G])([#b♯♭]?)(m(?!aj))?',
  caseSensitive: false,
  multiLine: true,
);

/// The chords of a sheet, in order: the chord lines' chords and any chord
/// written inside the lyrics as [C].
List<String> chordSheetChords(String text) {
  final chords = <String>[];
  for (final line in text.split('\n')) {
    if (playerChordIsChordLine(line)) {
      for (final token in line.split(RegExp(r'[\s|,;]+'))) {
        if (playerChordMatch(token) != null) chords.add(token);
      }
    } else {
      for (final m in RegExp(r'\[([^\[\]]+)\]').allMatches(line)) {
        if (playerChordMatch(m[1]!) != null) chords.add(m[1]!);
      }
    }
  }
  return chords;
}

/// The key the sheet is written in, or null when it has too few chords to
/// tell. A "Tom: X" line in the sheet wins; otherwise each of the 24 keys
/// is scored by how many chords belong to it (with the right major/minor
/// quality), and the tonic chord counts extra, most of all at the start and
/// the end of the song (where songs usually sit on their key's chord).
ChordSheetKey? detectChordSheetKey(String text) {
  final stated = _statedKey.firstMatch(text);
  if (stated != null) {
    final root = playerChordPitchClass(
      '${stated[1]!.toUpperCase()}${stated[2]}',
    );
    if (root != null) {
      return ChordSheetKey(root, minor: stated[3] != null, stated: true);
    }
  }
  final chords = <(int, _Quality)>[];
  for (final chord in chordSheetChords(text)) {
    final match = playerChordMatch(chord);
    final root = playerChordPitchClass(chord);
    if (match == null || root == null) continue;
    chords.add((root, _qualityOf(match[3] ?? '')));
  }
  if (chords.length < 3) return null;
  final distinct = chords.map((c) => c.$1).toSet();
  if (distinct.length < 2) return null;

  ChordSheetKey? best;
  var bestScore = double.negativeInfinity;
  for (final minor in [false, true]) {
    final degrees = minor ? _minorDegrees : _majorDegrees;
    final tonicQuality = minor ? _Quality.minor : _Quality.major;
    for (var tonic = 0; tonic < 12; tonic++) {
      var score = 0.0;
      for (final (index, (root, quality)) in chords.indexed) {
        final qualities = degrees[(root - tonic + 12) % 12];
        if (qualities == null) {
          score -= 1;
        } else if (qualities.contains(quality)) {
          score += 1;
        } else if (quality == _Quality.other) {
          score += .7;
        } else {
          score += .25;
        }
        if (root == tonic && quality == tonicQuality) {
          score += .5;
          if (index == 0) score += 1.5;
          if (index == chords.length - 1) score += 2;
        }
      }
      // A tie between a major key and its relative minor goes to the major
      // (the far more common reading), unless the minor tonic dominates.
      if (score > bestScore + (minor ? .01 : 0)) {
        bestScore = score;
        best = ChordSheetKey(tonic, minor: minor);
      }
    }
  }
  return best;
}

String? _keyCacheText;
ChordSheetKey? _keyCacheResult;

/// [detectChordSheetKey], remembering the last sheet (the sheet is drawn
/// again several times a second while the song plays).
ChordSheetKey? cachedChordSheetKey(String text) {
  if (text != _keyCacheText) {
    _keyCacheText = text;
    _keyCacheResult = detectChordSheetKey(text);
  }
  return _keyCacheResult;
}

// ---------------------------------------------------------------------------
// Chord shapes (as on Cifra Club: tap a chord, see how to play it).
// Data: chords-db by David Rubert (MIT), assets/chords/guitar.json.
// ---------------------------------------------------------------------------

/// One way to play a chord on the guitar.
@immutable
class ChordShape {
  const ChordShape({
    required this.frets,
    required this.fingers,
    required this.baseFret,
    required this.barres,
  });

  factory ChordShape.fromJson(Map<String, Object?> json) => ChordShape(
    frets: [for (final f in json['frets']! as List) (f as num).toInt()],
    fingers: [
      for (final f in (json['fingers'] as List?) ?? const [])
        (f as num).toInt(),
    ],
    baseFret: (json['baseFret'] as num?)?.toInt() ?? 1,
    barres: [
      for (final b in (json['barres'] as List?) ?? const []) (b as num).toInt(),
    ],
  );

  /// Low E to high E: -1 muted, 0 open, else the fret counted from
  /// [baseFret] (1 = the first fret drawn).
  final List<int> frets;
  final List<int> fingers;
  final int baseFret;
  final List<int> barres;
}

/// The chords-db names of the 12 keys.
const _dbKeys = [
  'C', 'Csharp', 'D', 'Eb', 'E', 'F', 'Fsharp', 'G', 'Ab', 'A', 'Bb', 'B', //
];
const _dbBassNames = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B', //
];

/// The chords-db suffixes to try for a cifra chord's extensions, best first,
/// ending with the plain triad so there is always something to show.
/// Brazilian cifras: C9 is C with an added 9th, C7M the major seventh,
/// C4 the suspended fourth, Cº the diminished seventh.
List<String> chordDbSuffixes(String extensions) {
  final e = extensions
      .replaceAll(' ', '')
      .replaceAll('♯', '#')
      .replaceAll('♭', 'b');
  final quality = _qualityOf(e);
  final halfDim = RegExp(r'ø|m7\(?[b-]5|m7\(?5-').hasMatch(e);
  final minor = quality == _Quality.minor || halfDim;
  final maj7 =
      RegExp(r'7M|maj7|Δ|7\+(?!\d)|M7|\(7M\)').hasMatch(e) ||
      RegExp(r'^m?\(?maj').hasMatch(e);
  final aug = RegExp(r'aug|^\+|5\+|\(#5\)|#5').hasMatch(e) && !maj7;
  final dim = RegExp(r'dim|°|º').hasMatch(e);
  final sus4 = RegExp(r'sus4|sus(?!2)|(^|[^\d#b])4').hasMatch(e);
  final sus2 = RegExp(r'sus2|(^|[^\d#b])2').hasMatch(e);
  final withoutMaj = e.replaceAll(RegExp(r'7M|maj7|M7|7\+(?!\d)'), '');
  final seven = RegExp(r'7').hasMatch(withoutMaj);
  final b9 = RegExp(r'b9|-9|9-').hasMatch(e);
  final s9 = RegExp(r'#9|\+9|9\+').hasMatch(e);
  final nine = RegExp(r'9').hasMatch(e);
  final six = RegExp(r'6').hasMatch(e);
  final eleven = RegExp(r'11').hasMatch(e);
  final s11 = RegExp(r'#11|\+11|11\+').hasMatch(e);
  final thirteen = RegExp(r'13').hasMatch(e);
  final b5 = RegExp(r'b5|-5|5-|\(5b\)').hasMatch(e);

  final wanted = <String>[];
  if (halfDim) {
    wanted.add('m7b5');
  } else if (dim) {
    wanted.addAll(
      e.contains('dim') && !seven ? ['dim', 'dim7'] : ['dim7', 'dim'],
    );
  } else if (minor) {
    if (maj7) {
      wanted.addAll([if (nine) 'mmaj9', if (eleven) 'mmaj11', 'mmaj7']);
    } else if (seven) {
      wanted.addAll([if (eleven) 'm11', if (nine) 'm9', 'm7']);
    } else if (six) {
      wanted.addAll([if (nine) 'm69', 'm6']);
    } else if (nine) {
      wanted.add('madd9');
    }
    wanted.add('minor');
  } else {
    if (aug) {
      wanted.add(seven ? 'aug7' : 'aug');
    } else if (sus4) {
      wanted.addAll([if (seven) '7sus4', 'sus4']);
    } else if (sus2) {
      wanted.add('sus2');
    } else if (maj7) {
      wanted.addAll([
        if (thirteen) 'maj13',
        if (eleven) 'maj11',
        if (nine) 'maj9',
        if (b5) 'maj7b5',
        'maj7',
      ]);
    } else if (seven) {
      wanted.addAll([
        if (b9) '7b9',
        if (s9) '7#9',
        if (thirteen) '13',
        if (s11) '9#11',
        if (eleven) '11',
        if (nine && b5) '9b5',
        if (nine && !b9 && !s9) '9',
        if (b5) '7b5',
        '7',
      ]);
    } else if (six) {
      wanted.add(nine ? '69' : '6');
    } else if (nine) {
      wanted.add('add9');
    }
    wanted.add('major');
  }
  return wanted;
}

Future<Map<String, Object?>>? _database;

/// The guitar chord data, read once from the app's assets.
Future<Map<String, Object?>> _loadDatabase(AssetBundle bundle) =>
    _database ??= bundle
        .loadString('assets/chords/guitar.json')
        .then((text) => jsonDecode(text) as Map<String, Object?>);

/// What the sheet shows for a chord: its shapes and, when the exact chord is
/// missing, the simpler chord shown instead.
@immutable
class ChordShapes {
  const ChordShapes({
    required this.chord,
    required this.shown,
    required this.shapes,
  });

  /// The chord as written in the cifra.
  final String chord;

  /// The chord whose shapes are drawn (the same, or a simpler one).
  final String shown;
  final List<ChordShape> shapes;

  bool get simplified => shown != chord;
}

/// Looks up how to play [chord] ("Am7", "C7/9", "D/F#", "Bº").
Future<ChordShapes?> findChordShapes(
  String chord, {
  AssetBundle? bundle,
}) async {
  final match = playerChordMatch(chord);
  final root = playerChordPitchClass(chord);
  if (match == null || root == null) return null;
  final Map<String, Object?> db;
  try {
    db = await _loadDatabase(bundle ?? rootBundle);
  } on Object {
    _database = null;
    return null;
  }
  final all = db['chords'] as Map<String, Object?>?;
  final entries = (all?[_dbKeys[root]] as List?)?.cast<Map<String, Object?>>();
  if (entries == null) return null;
  List<ChordShape>? shapesFor(String suffix) {
    for (final entry in entries) {
      if (entry['suffix'] == suffix) {
        return [
          for (final p in (entry['positions'] as List? ?? const []))
            ChordShape.fromJson((p as Map).cast<String, Object?>()),
        ];
      }
    }
    return null;
  }

  final extensions = match[3] ?? '';
  final suffixes = chordDbSuffixes(extensions);
  final rootName = chord.substring(0, match[2]!.isEmpty ? 1 : 2);
  // A bass note: the database has some slash chords ("C/E", "Am/G").
  if (match[4] != null) {
    final bass = playerChordPitchClass('${match[4]}${match[5]}');
    if (bass != null) {
      final minor = suffixes.contains('minor');
      final simple = extensions.isEmpty || extensions == 'm';
      final shapes = simple
          ? shapesFor('${minor ? 'm' : ''}/${_dbBassNames[bass]}')
          : null;
      if (shapes != null && shapes.isNotEmpty) {
        return ChordShapes(chord: chord, shown: chord, shapes: shapes);
      }
    }
  }
  for (final (index, suffix) in suffixes.indexed) {
    final shapes = shapesFor(suffix);
    if (shapes == null || shapes.isEmpty) continue;
    final exact = index == 0 && match[4] == null;
    return ChordShapes(
      chord: chord,
      shown: exact ? chord : '$rootName${_writtenSuffix(suffix)}',
      shapes: shapes,
    );
  }
  return null;
}

/// A chords-db suffix as a cifra writes it.
String _writtenSuffix(String suffix) => switch (suffix) {
  'major' => '',
  'minor' => 'm',
  'maj7' => '7M',
  'dim7' => 'º',
  'm7b5' => 'm7(b5)',
  'add9' => '9',
  'madd9' => 'm9',
  '9' => '7(9)',
  'm9' => 'm7(9)',
  '7b9' => '7(b9)',
  '7#9' => '7(#9)',
  '7b5' => '7(b5)',
  '69' => '6(9)',
  '7sus4' => '7(4)',
  'sus4' => '4',
  'sus2' => '2',
  final String other => other,
};

/// Shows how to play [chord] in a sheet from the bottom of the screen:
/// the chord's shapes, one at a time, with arrows for the others.
Future<void> showChordShapeSheet(BuildContext context, String chord) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      // As tall as the drawing needs (a phone lying down has little height).
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17181B),
      builder: (_) => ChordShapeView(chord: chord),
    );

class ChordShapeView extends StatefulWidget {
  const ChordShapeView({super.key, required this.chord, this.bundle});

  final String chord;
  final AssetBundle? bundle;

  @override
  State<ChordShapeView> createState() => _ChordShapeViewState();
}

class _ChordShapeViewState extends State<ChordShapeView> {
  late final Future<ChordShapes?> _shapes = findChordShapes(
    widget.chord,
    bundle: widget.bundle,
  );
  int _index = 0;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    child: FutureBuilder<ChordShapes?>(
      future: _shapes,
      builder: (context, snapshot) {
        final found = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 260,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return Column(
          key: const Key('chordShapeSheet'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.chord,
              key: const Key('chordShapeName'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (found == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  'Ainda não temos o desenho deste acorde.',
                  key: Key('chordShapeMissing'),
                  style: TextStyle(color: Colors.white70),
                ),
              )
            else ...[
              if (found.simplified)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Mostrado: ${found.shown}',
                    key: const Key('chordShapeSimplified'),
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: 190,
                height: 230,
                child: CustomPaint(
                  key: const Key('chordShapeDiagram'),
                  painter: ChordDiagramPainter(
                    found.shapes[_index.clamp(0, found.shapes.length - 1)],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    key: const Key('chordShapePrevious'),
                    tooltip: 'Posição anterior',
                    color: Colors.white,
                    onPressed: _index > 0
                        ? () => setState(() => _index--)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(
                    'Posição ${_index + 1} de ${found.shapes.length}',
                    key: const Key('chordShapePosition'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  IconButton(
                    key: const Key('chordShapeNext'),
                    tooltip: 'Posição seguinte',
                    color: Colors.white,
                    onPressed: _index < found.shapes.length - 1
                        ? () => setState(() => _index++)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// Draws a chord box: six strings (low E on the left), four frets, the nut
/// or the first fret's number, barres, fingers, and X / O above the strings.
class ChordDiagramPainter extends CustomPainter {
  const ChordDiagramPainter(this.shape);

  final ChordShape shape;

  static const _strings = 6, _frets = 4;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 34.0, bottom = 8.0, side = 28.0;
    final width = size.width - side * 2;
    final height = size.height - top - bottom;
    final stringGap = width / (_strings - 1);
    final fretGap = height / _frets;
    final line = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.4;
    for (var s = 0; s < _strings; s++) {
      final x = side + s * stringGap;
      canvas.drawLine(Offset(x, top), Offset(x, top + height), line);
    }
    for (var f = 0; f <= _frets; f++) {
      final y = top + f * fretGap;
      canvas.drawLine(Offset(side, y), Offset(side + width, y), line);
    }
    if (shape.baseFret <= 1) {
      canvas.drawRect(
        Rect.fromLTWH(side - 1, top - 5, width + 2, 6),
        Paint()..color = Colors.white,
      );
    } else {
      _text(
        canvas,
        '${shape.baseFret}ª',
        Offset(side - 20, top + fretGap / 2),
        13,
        Colors.white70,
      );
    }
    final dot = Paint()..color = const Color(0xFFFFD34F);
    final radius = (stringGap * .36).clamp(6.0, 13.0);
    for (final barre in shape.barres) {
      final strings = [
        for (var s = 0; s < shape.frets.length; s++)
          if (shape.frets[s] == barre) s,
      ];
      if (strings.length < 2) continue;
      final y = top + (barre - .5) * fretGap;
      canvas.drawRRect(
        RRect.fromLTRBR(
          side + strings.first * stringGap - radius,
          y - radius,
          side + strings.last * stringGap + radius,
          y + radius,
          Radius.circular(radius),
        ),
        dot,
      );
    }
    for (var s = 0; s < shape.frets.length && s < _strings; s++) {
      final x = side + s * stringGap;
      final fret = shape.frets[s];
      if (fret < 0) {
        _text(canvas, '×', Offset(x, top - 18), 16, Colors.white70);
      } else if (fret == 0) {
        canvas.drawCircle(
          Offset(x, top - 16),
          5,
          Paint()
            ..color = Colors.white70
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      } else {
        final y = top + (fret - .5) * fretGap;
        canvas.drawCircle(Offset(x, y), radius, dot);
        final finger = s < shape.fingers.length ? shape.fingers[s] : 0;
        if (finger > 0) {
          _text(canvas, '$finger', Offset(x, y), 12, Colors.black);
        }
      }
    }
  }

  void _text(Canvas canvas, String text, Offset centre, double size, Color c) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: c, fontSize: size, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      centre - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(ChordDiagramPainter oldDelegate) =>
      !identical(oldDelegate.shape, shape);
}
