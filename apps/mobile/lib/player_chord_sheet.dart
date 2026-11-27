import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

import 'chord_sheet.dart';
import 'chord_tools.dart';
import 'player_panel_model.dart';
import 'studio_native_pages.dart';
import 'studio_appearance.dart';

/// Chord sheet text: smaller than before (it looked too big on the iPhone)
/// and always monospaced, so chords stay above their syllables. iOS has no
/// "monospace" family; Menlo/Courier are its fixed-width fonts.
const double _chordFontMax = 13;
const List<String> _chordMonoFallback = ['Menlo', 'Courier New', 'Courier'];

/// Long songs with many verses exceed 10.000 characters on Cifras.com.br.
const int playerChordTextLimit = 60000;
const int playerChordLineLimit = 3000;
const int _fileByteLimit = 240000;
const LinearGradient playerChordDarkGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFF0D0E10), Color(0xFF1A1B1F), Color(0xFF292A2F)],
  stops: [0, 0.48, 1],
);
const String _example =
    '[Progressão de exemplo]\n\n'
    'C       G       Am      F\n'
    '1       2       3       4\n\n'
    'C       G       Am      F\n'
    'Toque quatro tempos em cada acorde.';

/// Text only: keep spaces and line breaks that align chords above lyrics.
String validatePlayerChordText(String text) {
  final normalized = text
      .replaceFirst(RegExp(r'^\uFEFF'), '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  if (normalized.trim().isEmpty) {
    throw const FormatException('Escreva ou importe uma cifra primeiro.');
  }
  if (normalized.length > playerChordTextLimit ||
      '\n'.allMatches(normalized).length >= playerChordLineLimit) {
    throw const FormatException(
      'A cifra pode ter até 60.000 caracteres e 3.000 linhas.',
    );
  }
  if (RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]').hasMatch(normalized)) {
    throw const FormatException('Escolha um ficheiro de texto simples (.txt).');
  }
  return normalized;
}

String decodePlayerChordFile(List<int> bytes) {
  if (bytes.length > _fileByteLimit) {
    throw const FormatException(
      'O ficheiro é demasiado grande (máximo 240 KB).',
    );
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Guarde a cifra como texto UTF-8 (.txt).');
  }
  return validatePlayerChordText(text);
}

/// Brazilian cifras write extensions after a slash (C7/9, D6/9) and use the
/// ordinal º for diminished; only a slash followed by a note is a bass.
final _chordSymbol = RegExp(
  r'^([A-G])([#b♯♭]?)((?:(?:maj|min|dim|aug|sus|add|m|M|Δ|ø|°|º|\+|-)\d*|\d+|[#b♯♭]\d+|\([^\s()]*\)|/[#b♯♭+-]?\d+)*)(?:/([A-G])([#b♯♭]?))?$',
);

const _sharpNames = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];
const _flatNames = [
  'C',
  'Db',
  'D',
  'Eb',
  'E',
  'F',
  'Gb',
  'G',
  'Ab',
  'A',
  'Bb',
  'B',
];

/// Local transposer: the shared one in study_tools does not know the
/// Brazilian forms above, so it would leave C7/9 or Bº untouched.
String _transposePlayerChord(String chord, int semitones) {
  final match = _chordSymbol.firstMatch(chord);
  if (match == null) return chord;
  // Only the root/bass spelling picks flats: the b in Bm7(b5) is no key hint.
  final flats = '${match[2]}${match[5] ?? ''}'.contains(RegExp('[b♭]'));
  String note(String root, String accidental) {
    final index = (playerChordPitchClass('$root$accidental')! + semitones) % 12;
    return (flats ? _flatNames : _sharpNames)[index];
  }

  final bass = match[4] == null ? '' : '/${note(match[4]!, match[5]!)}';
  return '${note(match[1]!, match[2]!)}${match[3]}$bass';
}

const playerChordNoteColors = <Color>[
  Color(0xFF5CA9FF), // C: azul
  Color(0xFF7AC7FF), // C#/Db: azul claro
  Color(0xFF5DD47A), // D: verde
  Color(0xFF80D9A3), // D#/Eb: verde menta
  Color(0xFFFF6B6B), // E: vermelho
  Color(0xFFC89362), // F: marrom
  Color(0xFFD9AC7A), // F#/Gb: marrom claro
  Color(0xFFFFD34F), // G: amarelo
  Color(0xFFF2B84B), // G#/Ab: amarelo âmbar
  Color(0xFFB695F5), // A: roxo
  Color(0xFFD0A8F5), // A#/Bb: roxo claro
  Color(0xFFF48FC7), // B: rosa
];

const playerChordNoteColorsLight = playerChordNoteColors;

const _lightChordOutline = <Shadow>[
  Shadow(color: Colors.black, offset: Offset(-1, -1)),
  Shadow(color: Colors.black, offset: Offset(0, -1)),
  Shadow(color: Colors.black, offset: Offset(1, -1)),
  Shadow(color: Colors.black, offset: Offset(-1, 0)),
  Shadow(color: Colors.black, offset: Offset(1, 0)),
  Shadow(color: Colors.black, offset: Offset(-1, 1)),
  Shadow(color: Colors.black, offset: Offset(0, 1)),
  Shadow(color: Colors.black, offset: Offset(1, 1)),
];

Color playerChordDisplayColor(int pitchClass, StudioAppearance appearance) {
  final customized = appearance.noteColors[pitchClass];
  return customized ?? playerChordNoteColors[pitchClass];
}

/// The parts of a cifra chord: 1 root, 2 accidental, 3 extensions,
/// 4–5 bass (null when [chord] is not a chord).
RegExpMatch? playerChordMatch(String chord) => _chordSymbol.firstMatch(chord);

/// The chord written at [offset] of a sheet's [text] (a tap there), the
/// same ones drawn in colour: on a chord line, or as [C] inside the lyrics.
String? playerChordAt(String text, int offset) {
  if (offset < 0 || offset > text.length) return null;
  final lineStart = text.lastIndexOf('\n', offset == 0 ? 0 : offset - 1) + 1;
  final lineEndAt = text.indexOf('\n', offset);
  final lineEnd = lineEndAt < 0 ? text.length : lineEndAt;
  if (lineStart > lineEnd) return null;
  final line = text.substring(lineStart, lineEnd);
  final column = offset - lineStart;
  final chordLine = _isChordLine(line);
  for (final match in RegExp(r'\[[^\[\]]+\]|[^\s|,;]+').allMatches(line)) {
    // A tap lands between two letters: the token's end counts as on it.
    if (column < match.start || column > match.end) continue;
    final token = match[0]!;
    final embedded = token.startsWith('[') && token.endsWith(']');
    final chord = embedded ? token.substring(1, token.length - 1) : token;
    if ((chordLine || embedded) && _chordSymbol.hasMatch(chord)) return chord;
  }
  return null;
}

/// A line made only of chords (and section names, "2x", "-").
bool playerChordIsChordLine(String line) => _isChordLine(line);

int? playerChordPitchClass(String chord) {
  final match = _chordSymbol.firstMatch(chord);
  if (match == null) return null;
  final root = switch (match[1]) {
    'C' => 0,
    'D' => 2,
    'E' => 4,
    'F' => 5,
    'G' => 7,
    'A' => 9,
    'B' => 11,
    _ => 0,
  };
  final accidental = switch (match[2]) {
    '#' || '♯' => 1,
    'b' || '♭' => -1,
    _ => 0,
  };
  return (root + accidental + 12) % 12;
}

// The sheet is drawn again on every player update (several times a
// second): the last result is reused while the text, colours and look are
// the same, instead of re-reading every line each time.
String? _spansText;
Map<int, Color>? _spansColors;
StudioAppearanceMode? _spansMode;
List<InlineSpan> _spansResult = const <InlineSpan>[];

List<InlineSpan> playerChordColorSpans(
  String text, {
  Map<int, Color> noteColors = const {},
  StudioAppearanceMode mode = StudioAppearanceMode.dark,
}) {
  if (text == _spansText &&
      identical(noteColors, _spansColors) &&
      mode == _spansMode) {
    return _spansResult;
  }
  final spans = _buildChordColorSpans(text, noteColors: noteColors, mode: mode);
  _spansText = text;
  _spansColors = noteColors;
  _spansMode = mode;
  _spansResult = spans;
  return spans;
}

List<InlineSpan> _buildChordColorSpans(
  String text, {
  required Map<int, Color> noteColors,
  required StudioAppearanceMode mode,
}) {
  final spans = <InlineSpan>[];
  for (final (index, line) in text.split('\n').indexed) {
    if (index > 0) spans.add(const TextSpan(text: '\n'));
    final chordLine = _isChordLine(line);
    var cursor = 0;
    for (final match in RegExp(r'\[[^\[\]]+\]|[^\s|,;]+').allMatches(line)) {
      final token = match[0]!;
      final embedded = token.startsWith('[') && token.endsWith(']');
      final chord = embedded ? token.substring(1, token.length - 1) : token;
      final pitchClass = (chordLine || embedded)
          ? playerChordPitchClass(chord)
          : null;
      if (pitchClass == null) continue;
      if (match.start > cursor) {
        spans.add(TextSpan(text: line.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: token,
          style: TextStyle(
            color: playerChordDisplayColor(
              pitchClass,
              StudioAppearance(mode: mode, noteColors: noteColors),
            ),
            backgroundColor: Colors.transparent,
            fontWeight: FontWeight.w700,
            shadows: mode == StudioAppearanceMode.light
                ? _lightChordOutline
                : null,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < line.length) spans.add(TextSpan(text: line.substring(cursor)));
  }
  return spans;
}

bool _isChordLine(String line) {
  final withoutSection = line.replaceFirst(
    RegExp(
      r'^\s*\[(?:intro|solo|refrão|refrao|verso|ponte|final|verse|chorus|bridge|outro|instrumental)\s*\d*\]\s*',
      caseSensitive: false,
    ),
    '',
  );
  final tokens = withoutSection
      .split(RegExp(r'[\s|,;]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  return tokens.any(_chordSymbol.hasMatch) &&
      tokens.every(
        (token) =>
            _chordSymbol.hasMatch(token) ||
            RegExp(r'^\(?\d+x\)?$').hasMatch(token) ||
            token == '-',
      );
}

/// Preserve chord start columns when a sharp/bass changes token width.
/// Explicit ChordPro [C] tokens may occur within lyrics; ordinary words may not.
String? _transposeText;
int? _transposeBy;
String _transposeResult = '';

/// [transposePlayerChordText], reusing the last result for the same text and
/// semitones (the sheet is rebuilt on every player update).
String _transposeCached(String text, int semitones) {
  if (semitones == _transposeBy && text == _transposeText) {
    return _transposeResult;
  }
  _transposeResult = transposePlayerChordText(text, semitones);
  _transposeText = text;
  _transposeBy = semitones;
  return _transposeResult;
}

String transposePlayerChordText(String text, int semitones) => text
    .split('\n')
    .map((line) {
      if (semitones % 12 == 0) return line;
      if (!_isChordLine(line)) {
        return line.replaceAllMapped(
          RegExp(r'\[([^\[\]]+)\]'),
          (match) => _chordSymbol.hasMatch(match[1]!)
              ? '[${_transposePlayerChord(match[1]!, semitones)}]'
              : match[0]!,
        );
      }
      final result = StringBuffer();
      var previousEnd = 0;
      for (final match in RegExp(r'[^\s|,;]+|[|,;]').allMatches(line)) {
        final gap = line.substring(previousEnd, match.start);
        if (gap.trim().isNotEmpty) {
          result.write(gap);
        } else {
          final wanted = match.start - result.length;
          result.write(
            ' ' *
                (wanted > 0
                    ? wanted
                    : gap.isNotEmpty
                    ? 1
                    : 0),
          );
        }
        final token = match[0]!;
        result.write(
          _chordSymbol.hasMatch(token)
              ? _transposePlayerChord(token, semitones)
              : token,
        );
        previousEnd = match.end;
      }
      result.write(line.substring(previousEnd));
      return result.toString();
    })
    .join('\n');

class PlayerChordSheet extends StatefulWidget {
  const PlayerChordSheet({
    super.key,
    required this.model,
    required this.sourceKey,
    required this.store,
    this.onSearch,
    this.onHide,
    this.onPullDown,
    this.lyricsOnly = false,
    this.fixedDarkBackground = false,
    this.revision = 0,
    this.appearance = const StudioAppearance(),
  });

  final PlayerPanelModel model;
  final String sourceKey;
  final ChordSheetStore store;
  final VoidCallback? onSearch;
  final VoidCallback? onHide;
  final VoidCallback? onPullDown;
  final bool lyricsOnly;
  final bool fixedDarkBackground;
  final int revision;
  final StudioAppearance appearance;

  @override
  PlayerChordSheetState createState() => PlayerChordSheetState();
}

class PlayerChordSheetState extends State<PlayerChordSheet> {
  BoxDecoration get _sheetDecoration =>
      // Inside the studio the frame around the sheet already is the card:
      // a second card here doubled its border and darkened its glass.
      widget.appearance.mode != StudioAppearanceMode.light &&
          widget.fixedDarkBackground
      ? BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(26),
        )
      : studioPanelDecoration(radius: 26, mode: widget.appearance.mode);

  Color get _textSurfaceColor => switch (widget.appearance.mode) {
    StudioAppearanceMode.light => Colors.white,
    StudioAppearanceMode.dark => const Color(0xFF151619),
    // Glass themes: a darker well inside the card, in the card's own tone
    // (the cards are dark glass now, lighter in the mixed themes).
    StudioAppearanceMode.glass =>
      studioGlassDarkPanels ? const Color(0x55090B0F) : const Color(0x66050608),
  };
  Color get _controlColor => switch (widget.appearance.mode) {
    StudioAppearanceMode.light => const Color(0xFFE8EEF4),
    StudioAppearanceMode.glass => const Color(0x2EFFFFFF),
    StudioAppearanceMode.dark => const Color(0xFF303034),
  };
  Color get _accentColor => widget.appearance.mode == StudioAppearanceMode.light
      ? const Color(0xFF193244)
      : Colors.white;
  Color get _mutedColor => widget.appearance.mode == StudioAppearanceMode.light
      ? const Color(0xFF526273)
      : studioMuted;
  final ScrollController _horizontalScroll = ScrollController();
  ChordSheet _sheet = const ChordSheet();
  bool _visible = true,
      _showExample = false,
      _loading = false,
      _choosing = false;
  String? _error;
  int _revision = 0;
  bool _savingTone = false;
  bool _changingAudioPitch = false;
  String? _measuredText;
  double? _measuredWidth;
  TextScaler? _measuredScaler;
  double _fittedFontSize = _chordFontMax;
  bool _needsHorizontalScroll = false;
  // The user's chord text size ("A-"/"A+"), kept between songs and sources.
  static const _textScaleKey = 'transpono.chordTextScale';
  static const _textScaleMin = 0.7, _textScaleMax = 2.0;
  double _textScale = 1;
  double? _measuredScale;

  Future<void> _loadTextScale() async {
    try {
      final saved = await SharedPreferencesAsync().getDouble(_textScaleKey);
      if (saved != null && mounted) {
        setState(() => _textScale = saved.clamp(_textScaleMin, _textScaleMax));
      }
    } on Object {
      // No preference store (tests): keep the default size.
    }
  }

  void _changeTextScale(double step) {
    final next = ((_textScale + step) * 10).round() / 10;
    setState(() => _textScale = next.clamp(_textScaleMin, _textScaleMax));
    unawaited(() async {
      try {
        await SharedPreferencesAsync().setDouble(_textScaleKey, _textScale);
      } on Object {
        // Only the remembered size is lost.
      }
    }());
  }

  ButtonStyle get _compactButton => studioSpotifySkin
      // Spotify: outlined round buttons, as on its player.
      ? IconButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: const Color(0x66FFFFFF),
          side: const BorderSide(color: Color(0x99FFFFFF), width: 1.5),
          shape: const CircleBorder(),
          minimumSize: const Size(36, 36),
          fixedSize: const Size(36, 36),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        )
      : IconButton.styleFrom(
          backgroundColor: _controlColor,
          minimumSize: const Size(30, 30),
          fixedSize: const Size(30, 30),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        );

  int get _displayPitch =>
      _sheet.transpose + (_sheet.followAudio ? widget.model.pitch.round() : 0);

  // Tappable chords (tap one: its shape, as on Cifra Club). The text stays
  // selectable: a plain tap puts the caret where the finger was, and the
  // chord under it opens.
  List<InlineSpan> _chordSpans(String text) => playerChordColorSpans(
    text,
    noteColors: widget.appearance.noteColors,
    mode: widget.appearance.mode,
  );

  String _shownText = '';

  void _selectionChanged(
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    if (cause != SelectionChangedCause.tap || !selection.isCollapsed) return;
    final chord = playerChordAt(_shownText, selection.baseOffset);
    if (chord != null) _showChord(chord);
  }

  /// "Tom: G" beside the ± buttons; held or read aloud: the key in words
  /// and, when moved, the sheet's original key.
  Widget _keyLabel(ChordSheetKey now, ChordSheetKey original, int pitch) {
    final words = pitch % 12 == 0
        ? now.spokenName
        : '${now.spokenName} · original: ${original.name}';
    return Tooltip(
      message: original.stated ? words : '$words (pelos acordes)',
      child: Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Tom: '),
            TextSpan(
              text: now.name,
              style: TextStyle(
                color: _accentColor,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ],
        ),
        key: const Key('playerChordKey'),
        semanticsLabel: 'Tom da cifra: $words',
        style: const TextStyle(fontSize: 12),
      ),
    );
  }

  void _showChord(String chord) {
    if (!mounted) return;
    unawaited(showChordShapeSheet(context, chord));
  }

  double _fontSizeFor(String text, double width, TextScaler scaler) {
    if (_measuredText == text &&
        _measuredWidth == width &&
        _measuredScaler == scaler &&
        _measuredScale == _textScale) {
      return _fittedFontSize;
    }
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    );
    var widest = 0.0;
    for (final line in text.split('\n')) {
      painter.text = TextSpan(
        text: line.isEmpty ? ' ' : line,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontFamilyFallback: _chordMonoFallback,
          fontSize: _chordFontMax,
        ),
      );
      painter.layout();
      if (painter.width > widest) widest = painter.width;
    }
    painter.dispose();
    final available = width.isFinite ? width.clamp(1.0, double.infinity) : 1.0;
    final fitted = widest > available
        ? (_chordFontMax * available / widest).clamp(9.0, _chordFontMax)
        : _chordFontMax;
    // A larger chosen size may no longer fit: the sheet then scrolls sideways.
    _fittedFontSize = fitted * _textScale;
    _needsHorizontalScroll =
        widest * _fittedFontSize / _chordFontMax > available + 1;
    _measuredScale = _textScale;
    _measuredText = text;
    _measuredWidth = width;
    _measuredScaler = scaler;
    return _fittedFontSize;
  }

  Future<void> _saveTone(int transpose, bool followAudio) async {
    if (_loading || _savingTone) return;
    final revision = _revision;
    final source = widget.sourceKey;
    final store = widget.store;
    setState(() => _savingTone = true);
    try {
      final latest = source.isEmpty
          ? store.temporarySheet
          : await store.read(source);
      if (!mounted || revision != _revision) return;
      final sheet = latest.copyWith(
        transpose: transpose.clamp(-48, 48),
        followAudio: followAudio,
      );
      if (source.isEmpty) {
        store.temporarySheet = sheet;
      } else {
        await store.save(source, sheet);
      }
      if (!mounted || revision != _revision) return;
      setState(() {
        _sheet = sheet;
        _error = null;
      });
    } on Object {
      if (mounted && revision == _revision) {
        setState(
          () => _error =
              'Não foi possível guardar o tom da cifra. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _savingTone = false);
    }
  }

  Future<void> _changeTone(int delta) async {
    if (_sheet.followAudio) {
      if (_changingAudioPitch) return;
      setState(() => _changingAudioPitch = true);
      try {
        // The visible cifra follows only the pitch acknowledged by the engine.
        await widget.model.changePitch(
          (widget.model.pitch + delta).clamp(-12, 12),
        );
      } on Object {
        if (mounted) {
          setState(() => _error = 'O áudio não confirmou a mudança de tom.');
        }
      } finally {
        if (mounted) setState(() => _changingAudioPitch = false);
      }
      return;
    }
    await _saveTone((_sheet.transpose + delta).clamp(-24, 24), false);
  }

  @override
  void initState() {
    super.initState();
    _read();
    unawaited(_loadTextScale());
  }

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PlayerChordSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sourceKey != widget.sourceKey ||
        oldWidget.store != widget.store ||
        oldWidget.revision != widget.revision) {
      _read();
    }
  }

  Future<void> _read() async {
    if (_horizontalScroll.hasClients) _horizontalScroll.jumpTo(0);
    final revision = ++_revision;
    _sheet = const ChordSheet();
    _visible = true;
    _showExample = false;
    _error = null;
    _loading = true;
    try {
      final sheet = widget.sourceKey.isEmpty
          ? widget.store.temporarySheet
          : await widget.store.read(widget.sourceKey);
      if (!mounted || revision != _revision) return;
      setState(() {
        _sheet = sheet;
        _showExample = false;
      });
    } on Object {
      if (mounted && revision == _revision) {
        setState(
          () => _error =
              'Não foi possível ler a cifra guardada. Tente novamente.',
        );
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  /// Opens the same chooser from the Cifra button beside Abrir ficheiro.
  Future<void> choose() async {
    if (_choosing || _loading || !mounted) return;
    _choosing = true;
    final source = widget.sourceKey;
    final store = widget.store;
    final revision = _revision;
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => _ChordChooser(
          initial: _sheet.notes,
          visible: _visible,
          sourceSelected: source.isNotEmpty,
          onApply: (text, visible, example) async {
            void checkSource() {
              if (!mounted || revision != _revision) {
                throw const FormatException(
                  'A música mudou. Feche e escolha a cifra da música atual.',
                );
              }
            }

            checkSource();
            var sheet = _sheet;
            if (text != null) {
              final validated = validatePlayerChordText(text);
              if (source.isNotEmpty) {
                // Read again to preserve edits made in the synchronized view.
                final latest = await store.read(source);
                checkSource();
                sheet = latest.copyWith(notes: validated);
                await store.save(source, sheet);
              } else {
                sheet = sheet.copyWith(notes: validated);
                store.temporarySheet = sheet;
              }
            }
            checkSource();
            setState(() {
              _sheet = sheet;
              _visible = visible;
              _showExample = example;
              _error = null;
            });
          },
        ),
      );
    } finally {
      _choosing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final pitch = _displayPitch;
        final ready = !_loading && !_savingTone;
        final canChange =
            ready &&
            !_changingAudioPitch &&
            (!_sheet.followAudio ||
                (widget.model.loaded &&
                    !widget.model.busy &&
                    widget.model.canPitch));
        final original = _showExample ? _example : _sheet.notes;
        final text = _transposeCached(original, pitch);
        _shownText = text;
        // The key the sheet is in now (its own key moved by the ± buttons).
        final originalKey = cachedChordSheetKey(original);
        final sheetKey = originalKey?.transposed(pitch);
        if (widget.lyricsOnly) {
          return Container(
            key: const Key('playerChordSheet'),
            decoration: _sheetDecoration,
            clipBehavior: Clip.antiAlias,
            child: NotificationListener<OverscrollNotification>(
              onNotification: (notification) {
                if (notification.metrics.axis == Axis.vertical &&
                    notification.overscroll < -4) {
                  widget.onPullDown?.call();
                }
                return false;
              },
              child: SingleChildScrollView(
                key: const Key('pinnedChordTextScroll'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final fontSize = _fontSizeFor(
                      text,
                      box.maxWidth,
                      MediaQuery.textScalerOf(context),
                    );
                    return Scrollbar(
                      controller: _horizontalScroll,
                      thumbVisibility: _needsHorizontalScroll,
                      child: SingleChildScrollView(
                        controller: _horizontalScroll,
                        scrollDirection: Axis.horizontal,
                        child: SelectableText.rich(
                          key: const Key('playerChordText'),
                          TextSpan(children: _chordSpans(text)),
                          onSelectionChanged: _selectionChanged,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontFamilyFallback: _chordMonoFallback,
                            fontSize: fontSize,
                            height: 1.8,
                            color:
                                widget.appearance.mode ==
                                    StudioAppearanceMode.light
                                ? Colors.black
                                : studioSpotifySkin
                                ? Colors.white
                                : null,
                            fontWeight:
                                widget.appearance.mode ==
                                        StudioAppearanceMode.light ||
                                    studioSpotifySkin
                                ? FontWeight.w700
                                : null,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        }
        return Container(
          key: const Key('playerChordSheet'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: _sheetDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (!studioSpotifySkin) ...[
                    Icon(
                      Icons.library_music_outlined,
                      color: _accentColor,
                      size: 21,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _showExample
                              ? 'Cifra de exemplo'
                              : _sheet.sourceTitle.isNotEmpty
                              ? _sheet.sourceTitle
                              : 'Minha cifra',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: studioSpotifySkin ? 22 : 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // No "repor" button (the tone steps back with −), and no
                  // search here where the studio has its own "Trocar cifra".
                  if (widget.onSearch == null)
                    IconButton(
                      key: const Key('playerChordEdit'),
                      tooltip: 'Editar cifra',
                      style: IconButton.styleFrom(
                        backgroundColor: _controlColor,
                      ),
                      onPressed: _loading ? null : choose,
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  if (widget.onHide != null)
                    IconButton(
                      key: const Key('playerChordHide'),
                      tooltip: 'Esconder cifra',
                      style: IconButton.styleFrom(
                        backgroundColor: studioSpotifySkin
                            ? Colors.transparent
                            : _controlColor,
                      ),
                      onPressed: widget.onHide,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.visibility_off_outlined, size: 20),
                    ),
                ],
              ),
              if (_showExample || widget.sourceKey.isEmpty)
                Text(
                  _showExample
                      ? 'Exercício original · não é a cifra da música em reprodução.'
                      : widget.sourceKey.isEmpty
                      ? 'Cifra temporária · escolha uma música para guardar por faixa.'
                      : widget.model.title,
                  style: TextStyle(color: _mutedColor, fontSize: 12),
                ),
              // One line: chord key and text size, small enough to fit; on a
              // very narrow screen the whole row scales down.
              // The tone on the left, the text size against the right edge.
              LayoutBuilder(
                builder: (context, row) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: row.maxWidth),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!studioSpotifySkin) ...[
                              if (sheetKey == null)
                                const Text(
                                  'Tom da cifra',
                                  style: TextStyle(fontSize: 12),
                                )
                              else
                                _keyLabel(sheetKey, originalKey!, pitch),
                              const SizedBox(width: 4),
                            ],
                            IconButton(
                              key: const Key('playerChordPitchDown'),
                              tooltip: 'Diminuir tonalidade da cifra',
                              style: _compactButton,
                              iconSize: 16,
                              onPressed:
                                  canChange &&
                                      (_sheet.followAudio
                                          ? widget.model.pitch > -12
                                          : _sheet.transpose > -24)
                                  ? () => _changeTone(-1)
                                  : null,
                              icon: const Icon(Icons.remove),
                            ),
                            SizedBox(width: studioSpotifySkin ? 8 : 4),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (studioSpotifySkin)
                                  Text(
                                    sheetKey == null
                                        ? 'TOM'
                                        : 'TOM ${sheetKey.name}',
                                    key: sheetKey == null
                                        ? null
                                        : const Key('playerChordKey'),
                                    style: TextStyle(
                                      color: _mutedColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: .9,
                                    ),
                                  ),
                                Text(
                                  pitch == 0
                                      ? 'Original'
                                      : '${pitch > 0 ? '+' : ''}$pitch st',
                                  key: const Key('playerChordPitchValue'),
                                  style: TextStyle(
                                    color: studioSpotifySkin
                                        ? Colors.white
                                        : _accentColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: studioSpotifySkin ? 15 : 12,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(width: studioSpotifySkin ? 8 : 4),
                            IconButton(
                              key: const Key('playerChordPitchUp'),
                              tooltip: 'Aumentar tonalidade da cifra',
                              style: _compactButton,
                              iconSize: 16,
                              onPressed:
                                  canChange &&
                                      (_sheet.followAudio
                                          ? widget.model.pitch < 12
                                          : _sheet.transpose < 24)
                                  ? () => _changeTone(1)
                                  : null,
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: const Key('playerChordTextSmaller'),
                              tooltip: 'Diminuir letra da cifra',
                              style: _compactButton,
                              iconSize: 16,
                              onPressed: _textScale > _textScaleMin + 0.01
                                  ? () => _changeTextScale(-0.1)
                                  : null,
                              icon: studioSpotifySkin
                                  ? const Text(
                                      'A−',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : const Icon(Icons.text_decrease),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${(_textScale * 100).round()}%',
                              key: const Key('playerChordTextScale'),
                              style: TextStyle(
                                color: studioSpotifySkin
                                    ? Colors.white
                                    : _accentColor,
                                fontWeight: FontWeight.w700,
                                fontSize: studioSpotifySkin ? 14 : 12,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              key: const Key('playerChordTextLarger'),
                              tooltip: 'Aumentar letra da cifra',
                              style: _compactButton,
                              iconSize: 16,
                              onPressed: _textScale < _textScaleMax - 0.01
                                  ? () => _changeTextScale(0.1)
                                  : null,
                              icon: studioSpotifySkin
                                  ? const Text(
                                      'A+',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : const Icon(Icons.text_increase),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (_loading) const LinearProgressIndicator(),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
                TextButton(
                  onPressed: _read,
                  child: const Text('Tentar novamente'),
                ),
              ],
              Container(
                key: const Key('playerChordTextSurface'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: widget.appearance.mode == StudioAppearanceMode.dark
                      ? widget.fixedDarkBackground
                            ? Colors.transparent
                            : null
                      : _textSurfaceColor,
                  gradient: widget.appearance.mode == StudioAppearanceMode.dark
                      ? widget.fixedDarkBackground
                            ? null
                            : playerChordDarkGradient
                      : null,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final fontSize = _fontSizeFor(
                      text,
                      box.maxWidth,
                      MediaQuery.textScalerOf(context),
                    );
                    return SelectableText.rich(
                      key: const Key('playerChordText'),
                      TextSpan(children: _chordSpans(text)),
                      onSelectionChanged: _selectionChanged,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontFamilyFallback: _chordMonoFallback,
                        fontSize: fontSize,
                        height: 1.8,
                        color:
                            widget.appearance.mode == StudioAppearanceMode.light
                            ? Colors.black
                            : studioSpotifySkin
                            ? Colors.white
                            : null,
                        fontWeight:
                            widget.appearance.mode ==
                                    StudioAppearanceMode.light ||
                                studioSpotifySkin
                            ? FontWeight.w700
                            : null,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

typedef _ApplyChord = Future<void> Function(
  String? text,
  bool visible,
  bool example,
);

class _ChordChooser extends StatefulWidget {
  const _ChordChooser({
    required this.initial,
    required this.visible,
    required this.sourceSelected,
    required this.onApply,
  });
  final String initial;
  final bool visible, sourceSelected;
  final _ApplyChord onApply;

  @override
  State<_ChordChooser> createState() => _ChordChooserState();
}

class _ChordChooserState extends State<_ChordChooser> {
  late final _text = TextEditingController(text: widget.initial);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Escolher cifra em texto',
        type: FileType.custom,
        allowedExtensions: ['txt'],
      );
      if (picked == null || !mounted) return;
      if (picked.extension?.toLowerCase() != 'txt') {
        throw const FormatException(
          'Escolha um ficheiro de texto simples (.txt).',
        );
      }
      if ((picked.lengthSync() ?? 0) > _fileByteLimit) {
        throw const FormatException(
          'O ficheiro é demasiado grande (máximo 240 KB).',
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in picked.readAsByteStream()) {
        if (bytes.length + chunk.length > _fileByteLimit) {
          throw const FormatException(
            'O ficheiro é demasiado grande (máximo 240 KB).',
          );
        }
        bytes.add(chunk);
      }
      final text = decodePlayerChordFile(bytes.takeBytes());
      if (mounted) _text.text = text;
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(
          () => _error =
              'Não foi possível importar. O texto anterior foi mantido.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply({
    String? text,
    bool visible = true,
    bool example = false,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onApply(text, visible, example);
      if (mounted) Navigator.pop(context);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(
          () => _error = 'Não foi possível guardar. O texto continua disponível para tentar novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Escolher cifra'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Cole a letra com os acordes no tom original, ou importe um ficheiro .txt em UTF-8.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('playerChordImport'),
                onPressed: _busy ? null : _import,
                icon: const Icon(Icons.upload_file),
                label: const Text('Importar cifra .txt'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('playerChordInput'),
                controller: _text,
                enabled: !_busy,
                minLines: 5,
                maxLines: 9,
                maxLength: playerChordTextLimit,
                autocorrect: false,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                decoration: const InputDecoration(
                  labelText: 'Cifra e letra',
                  hintText: 'C       G       Am      F\nEscreva a letra aqui…',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              if (!widget.sourceSelected)
                Text(
                  'Sem música selecionada, a cifra fica apenas nesta sessão.',
                  style: TextStyle(color: studioMuted, fontSize: 12),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('playerChordExample'),
                onPressed: _busy ? null : () => _apply(example: true),
                child: const Text('Mostrar exemplo C · G · Am · F'),
              ),
              if (widget.visible)
                TextButton(
                  key: const Key('playerChordHide'),
                  onPressed: _busy ? null : () => _apply(visible: false),
                  child: const Text('Ocultar cifra'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('playerChordCancel'),
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('playerChordSave'),
          onPressed: _busy ? null : () => _apply(text: _text.text),
          child: Text(
            _busy
                ? 'A preparar…'
                : widget.sourceSelected
                ? 'Guardar e mostrar'
                : 'Mostrar cifra',
          ),
        ),
      ],
    ),
  );
}
