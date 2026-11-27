import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transpose_mobile/vocal_warmup.dart';

void main() {
  test('sobe meio tom de cada vez e volta a descer', () {
    expect(vocalWarmupRoots(48, steps: 3), [48, 49, 50, 51, 50, 49, 48]);
  });

  test('a nota de referência é a do piano (Lá 440)', () {
    expect(midiFrequency(69), closeTo(440, .001));
    expect(midiFrequency(60), closeTo(261.63, .01));
  });

  test('cada exercício gera um WAV válido, com som', () {
    for (final exercise in VocalExercise.values) {
      final wav = buildVocalWarmupWav(
        exercise: exercise,
        range: VoiceRange.medium,
        steps: 2,
      );
      final data = ByteData.sublistView(wav);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(data.getUint32(24, Endian.little), 22050);
      final frames = data.getUint32(40, Endian.little) ~/ 2;
      expect(frames, greaterThan(22050));
      var peak = 0;
      for (var i = 0; i < frames; i++) {
        final v = data.getInt16(44 + i * 2, Endian.little).abs();
        if (v > peak) peak = v;
      }
      expect(peak, greaterThan(3000), reason: exercise.name);
      expect(peak, lessThanOrEqualTo(32767));
    }
  });

  test('o aquecimento inteiro cabe num ficheiro razoável', () {
    final wav = buildVocalWarmupWav(
      exercise: VocalExercise.octaveScale,
      range: VoiceRange.high,
      bpm: 76,
    );
    // The longest exercise at the slowest tempo: under 10 MB.
    expect(wav.length, lessThan(10 * 1024 * 1024));
  });

  test('o treino completo segue a ordem dos vídeos', () {
    expect(vocalWarmupSession.first, VocalExercise.longNote);
    expect(vocalWarmupSession.last, VocalExercise.coolDown);
    expect(vocalWarmupSession, contains(VocalExercise.fiveNoteScale));
    expect(VocalExercise.fiveNoteScale.pattern, [0, 2, 4, 5, 7, 5, 4, 2, 0]);
    expect(VocalExercise.cheeks.pattern, [0, 12, 0]);
    expect(vocalWarmupBodySteps, hasLength(6));
  });

  test('a nota segurada do vibrato dura mais do que as outras', () {
    int frames(VocalExercise e) => ByteData.sublistView(
      buildVocalWarmupWav(exercise: e, range: VoiceRange.medium, steps: 1),
    ).getUint32(40, Endian.little);
    // Same three notes, but the vibrato holds the last one 4 beats longer.
    expect(
      frames(VocalExercise.vibrato),
      greaterThan(frames(VocalExercise.staccato)),
    );
  });

  test('rejeita andamentos fora do intervalo', () {
    expect(
      () => buildVocalWarmupWav(
        exercise: VocalExercise.siren,
        range: VoiceRange.low,
        bpm: 20,
      ),
      throwsRangeError,
    );
  });

  test('a pesquisa do acompanhamento pede vídeos diretos', () {
    expect(vocalAccompanimentSearch, contains('aquecimento vocal'));
    expect(vocalAccompanimentSearch, contains('sem conversa'));
  });
}
