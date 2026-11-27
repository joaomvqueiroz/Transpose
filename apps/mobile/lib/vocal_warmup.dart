import 'dart:math' as math;
import 'dart:typed_data';

/// Vocal warm-up melodies, played as a soft piano-like guide that climbs
/// one semitone at a time and comes back down (the usual way singers warm
/// up: a chord gives the starting note, then the pattern is sung on it).
///
/// Patterns are scale degrees in semitones above the step's root.
///
/// The list follows the order of a full session, as in the "sem conversa"
/// warm-up and daily-training videos (Cantar Bem, Claudio Olliver): a long
/// easy note, sirens, the vocalize with lip trills, octave jumps with full
/// cheeks, agility with vowels, vibrato, and a cool-down sigh at the end.
/// The patterns were read from those videos' piano (a note tracker on their
/// audio), the instructions from their captions.
enum VocalExercise {
  longNote(
    'Nota longa',
    'Vibração de lábios (brrr), de língua (trrr) ou um «zzz» numa nota '
        'confortável. Volume baixo, sem empurrar o ar nem esvaziar os pulmões.',
    [0],
    noteBeats: 6,
  ),
  humming(
    'Boca fechada',
    'Com a boca fechada (mmm), sinta vibrar a cara. Ótimo para começar.',
    [0, 2, 4, 2, 0],
  ),
  wideSiren(
    'Sirene ampla',
    'Em «u», deslize devagar do grave ao agudo e volte. Leve: se forçar, '
        'pare e relaxe.',
    [0, 12, 0],
    glide: true,
    glideBeats: 6,
  ),
  siren(
    'Sirene curta',
    'Deslize a voz da nota de baixo à de cima e volte, em «u» ou «ng».',
    [0, 7, 0],
    glide: true,
  ),
  fiveNoteScale(
    'Vocalize com vibração',
    'Escala 1-2-3-4-5-4-3-2-1 com vibração de lábios ou de língua. Homens '
        'na nota tocada; mulheres podem cantar uma oitava acima.',
    [0, 2, 4, 5, 7, 5, 4, 2, 0],
  ),
  cheeks(
    'Bochecha cheia',
    'Bochechas cheias de ar, soltando um pouco (som de «bu»): salte à oitava '
        'e volte. Se ficar tonto, pare e respire.',
    [0, 12, 0],
    noteBeats: 1.6,
  ),
  agility(
    'Agilidade com vogais',
    'Rápido e leve, mudando a vogal a cada repetição: «a», «é», «i», «ó», '
        '«u». Respire pelo nariz e pela boca ao mesmo tempo.',
    [0, 2, 4, 5, 7, 5, 4, 2, 0],
    noteBeats: .45,
  ),
  vibrato(
    'Vibrato',
    'Suba 1-3-5 e segure a última nota; no fim deixe a voz ondular. O '
        'movimento das mãos ajuda. Sem pressão.',
    [0, 4, 7],
    holdBeats: 4,
    vibratoLast: true,
  ),
  majorArpeggio(
    'Arpejo',
    'Em «iá» ou «nô»: suba e desça sem empurrar o agudo.',
    [0, 4, 7, 12, 7, 4, 0],
  ),
  staccato('Staccato', 'Notas curtas em «há», com apoio da barriga.', [
    0,
    4,
    7,
    4,
    0,
  ], short: true),
  octaveScale(
    'Escala de oitava',
    'Em «lá»: a escala inteira, a subir e a descer.',
    [0, 2, 4, 5, 7, 9, 11, 12, 11, 9, 7, 5, 4, 2, 0],
  ),
  coolDown(
    'Desaquecimento',
    'No fim do treino: um suspiro ou bocejo em «u», do agudo ao grave, bem '
        'leve.',
    [12, 0],
    glide: true,
    glideBeats: 5,
  );

  const VocalExercise(
    this.title,
    this.hint,
    this.pattern, {
    this.glide = false,
    this.short = false,
    this.noteBeats = .8,
    this.glideBeats = 4,
    this.holdBeats = 0,
    this.vibratoLast = false,
  });

  final String title;
  final String hint;
  final List<int> pattern;

  /// One continuous slide through the pattern's notes (the sirens).
  final bool glide;

  /// Detached notes (staccato).
  final bool short;

  /// How long each note lasts, in beats.
  final double noteBeats;

  /// How long a slide lasts, in beats.
  final double glideBeats;

  /// Extra beats on the last note (held).
  final double holdBeats;

  /// The held last note wavers like a vibrato.
  final bool vibratoLast;
}

/// Before singing (no sound to follow): loosening up, from the videos.
const List<String> vocalWarmupBodySteps = [
  'Rode o pescoço devagar, 3 vezes para cada lado.',
  'Sacuda os ombros 3 vezes.',
  'Mastigue de boca aberta, exagerando, 10 vezes.',
  'Estique a língua para fora 10 vezes.',
  'Gire a língua à frente dos dentes, devagar, para um lado e para o outro.',
  'Boceje com som (o «vocal fry», a voz a estalar) e deixe a voz descer.',
];

/// The order of a full session, as in the videos.
const List<VocalExercise> vocalWarmupSession = [
  VocalExercise.longNote,
  VocalExercise.wideSiren,
  VocalExercise.fiveNoteScale,
  VocalExercise.cheeks,
  VocalExercise.agility,
  VocalExercise.vibrato,
  VocalExercise.coolDown,
];

/// Where the exercise starts, for each kind of voice (MIDI notes: 48 = C3).
enum VoiceRange {
  low('Voz grave', 45),
  medium('Voz média', 48),
  high('Voz aguda', 55);

  const VoiceRange(this.label, this.startMidi);
  final String label;
  final int startMidi;
}

double midiFrequency(num midi) =>
    440 * math.pow(2, (midi - 69) / 12).toDouble();

/// How many semitone steps the exercise climbs before coming back down.
const int vocalWarmupSteps = 7;

/// The roots the exercise is sung on: up [steps] semitones from [startMidi]
/// and back down to it.
List<int> vocalWarmupRoots(int startMidi, {int steps = vocalWarmupSteps}) => [
  for (var i = 0; i <= steps; i++) startMidi + i,
  for (var i = steps - 1; i >= 0; i--) startMidi + i,
];

/// The whole warm-up as one mono 16-bit WAV: for every root a short chord
/// (the starting note), a beat of silence, the pattern, and a breath.
Uint8List buildVocalWarmupWav({
  required VocalExercise exercise,
  required VoiceRange range,
  int bpm = 92,
  int steps = vocalWarmupSteps,
  int sampleRate = 22050,
}) {
  if (bpm < 50 || bpm > 160) throw RangeError.range(bpm, 50, 160, 'bpm');
  if (steps < 1 || steps > 12) throw RangeError.range(steps, 1, 12, 'steps');
  final beat = sampleRate * 60 / bpm;
  final note = exercise.short ? beat : beat * exercise.noteBeats;
  final roots = vocalWarmupRoots(range.startMidi, steps: steps);
  final patternLength = exercise.glide
      ? beat * exercise.glideBeats
      : note * exercise.pattern.length + beat * exercise.holdBeats;
  final perStep =
      beat * 2 /* chord + rest */ + patternLength + beat /* breath */;
  final frames = (perStep * roots.length).ceil();
  final mix = Float32List(frames);

  void tone(
    double startFrame,
    double length,
    double Function(double t) freq, {
    double gain = .32,
    bool detached = false,
  }) {
    final start = startFrame.round();
    final count = length.round();
    final sounding = detached ? (count * .45).round() : count;
    var phase = 0.0;
    final attack = sampleRate * .012;
    final release = sampleRate * .06;
    for (var i = 0; i < count && start + i < frames; i++) {
      if (i >= sounding + release) break;
      final t = i / sampleRate;
      phase += 2 * math.pi * freq(t) / sampleRate;
      // A plucked-then-held envelope: a soft piano-like start that settles.
      final double envelope;
      if (i < attack) {
        envelope = i / attack;
      } else if (i < sounding) {
        envelope = .55 + .45 * math.exp(-(i - attack) / (sampleRate * .18));
      } else {
        envelope = .55 * (1 - (i - sounding) / release);
      }
      final sample =
          math.sin(phase) +
          .45 * math.sin(phase * 2) +
          .18 * math.sin(phase * 3) +
          .07 * math.sin(phase * 4);
      mix[start + i] += sample * envelope * gain / 1.7;
    }
  }

  for (final (index, root) in roots.indexed) {
    final at = index * perStep;
    // The step's chord (root, third, fifth), so the singer hears the key.
    for (final interval in const [0, 4, 7]) {
      final f = midiFrequency(root + interval - 12);
      tone(at, beat * 1.6, (_) => f, gain: .18);
    }
    final melodyStart = at + beat * 2;
    if (exercise.glide) {
      final points = exercise.pattern;
      final length = patternLength / sampleRate;
      final segments = points.length - 1;
      tone(melodyStart, patternLength, (t) {
        // From note to note of the pattern, easing in and out of each.
        final x = (t / length).clamp(0.0, 1.0) * segments;
        final i = x.floor().clamp(0, segments - 1);
        final ease = .5 - .5 * math.cos(math.pi * (x - i));
        final midi = points[i] + (points[i + 1] - points[i]) * ease;
        return midiFrequency(root + midi);
      });
    } else {
      final last = exercise.pattern.length - 1;
      for (final (n, interval) in exercise.pattern.indexed) {
        final f = midiFrequency(root + interval);
        final held = n == last ? note + beat * exercise.holdBeats : note;
        final wavers = n == last && exercise.vibratoLast;
        final heldSeconds = held / sampleRate;
        tone(
          melodyStart + n * note,
          held,
          wavers
              ? (t) =>
                    // Steady first, then about 5.5 waves a second.
                    t < heldSeconds * .35
                    ? f
                    : f * (1 + .012 * math.sin(2 * math.pi * 5.5 * t))
              : (_) => f,
          detached: exercise.short,
        );
      }
    }
  }

  final data = ByteData(44 + frames * 2);
  void label(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      data.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  label(0, 'RIFF');
  data.setUint32(4, 36 + frames * 2, Endian.little);
  label(8, 'WAVE');
  label(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  label(36, 'data');
  data.setUint32(40, frames * 2, Endian.little);
  for (var i = 0; i < frames; i++) {
    final v = (mix[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}

/// What "Acompanhamento vocal" searches on YouTube: warm-up videos that go
/// straight to the exercises, with no talking first.
const String vocalAccompanimentSearch =
    'aquecimento vocal direto sem conversa vocalize piano';
