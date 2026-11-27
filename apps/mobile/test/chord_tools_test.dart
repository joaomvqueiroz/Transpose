import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transpose_mobile/chord_tools.dart';

/// Reads the real chord data from the app's assets folder.
class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final bytes = await File(key).readAsBytes();
    return ByteData.sublistView(bytes);
  }
}

void main() {
  group('tom da cifra', () {
    test('lê o tom de uma progressão maior', () {
      const sheet =
          '[Intro] G  D  Em  C\n'
          '\n'
          'G              D\n'
          'Quando a noite vem\n'
          'Em             C\n'
          'tudo fica bem\n'
          'G   D   G\n';
      final key = detectChordSheetKey(sheet);
      expect(key?.name, 'G');
      expect(key?.minor, isFalse);
      expect(key?.spokenName, 'Sol maior');
    });

    test('lê um tom menor quando a música começa e acaba no acorde menor', () {
      const sheet =
          'Am      F       C       G\n'
          'letra\n'
          'Am      Dm      E7      Am\n';
      final key = detectChordSheetKey(sheet);
      expect(key?.name, 'Am');
      expect(key?.spokenName, 'Lá menor');
    });

    test('formas brasileiras: C7M, Dm7, G7/9, Bº', () {
      const sheet = 'C7M  Am7  Dm7  G7/9\nletra\nC7M  Bº  Dm7  G7  C\n';
      expect(detectChordSheetKey(sheet)?.name, 'C');
    });

    test('um "Tom: X" escrito na cifra vale mais do que os acordes', () {
      const sheet = 'Tom: Bb\n\nC  G  Am  F\nletra\nC  G  C\n';
      final key = detectChordSheetKey(sheet);
      expect(key?.name, 'Bb');
      expect(key?.stated, isTrue);
    });

    test('poucos acordes: sem tom', () {
      expect(detectChordSheetKey('C\nletra'), isNull);
      expect(detectChordSheetKey('só letra, sem acordes'), isNull);
    });

    test('o tom acompanha os botões ± e escreve-se como na cifra', () {
      const g = ChordSheetKey(7, minor: false);
      expect(g.transposed(2).name, 'A');
      expect(g.transposed(-2).name, 'F');
      expect(g.transposed(3).name, 'Bb');
      expect(const ChordSheetKey(2, minor: true).transposed(-4).name, 'Bbm');
      expect(const ChordSheetKey(6, minor: true).name, 'F#m');
    });

    test('acordes dentro da letra ([C]) também contam', () {
      const sheet =
          '[D]Canta [A]comigo [Bm]agora [G]sim\n[D]fim [A]e [D]pronto';
      expect(detectChordSheetKey(sheet)?.name, 'D');
    });
  });

  group('desenho dos acordes', () {
    test('sufixos das cifras brasileiras', () {
      expect(chordDbSuffixes('').first, 'major');
      expect(chordDbSuffixes('m').first, 'minor');
      expect(chordDbSuffixes('7').first, '7');
      expect(chordDbSuffixes('m7').first, 'm7');
      expect(chordDbSuffixes('7M').first, 'maj7');
      expect(chordDbSuffixes('maj7').first, 'maj7');
      expect(chordDbSuffixes('9').first, 'add9');
      expect(chordDbSuffixes('7/9').first, '9');
      expect(chordDbSuffixes('7(9)').first, '9');
      expect(chordDbSuffixes('m7(b5)').first, 'm7b5');
      expect(chordDbSuffixes('º').first, 'dim7');
      expect(chordDbSuffixes('dim').first, 'dim');
      expect(chordDbSuffixes('4').first, 'sus4');
      expect(chordDbSuffixes('7(4)').first, '7sus4');
      expect(chordDbSuffixes('sus2').first, 'sus2');
      expect(chordDbSuffixes('6/9').first, '69');
      expect(chordDbSuffixes('m6').first, 'm6');
      expect(chordDbSuffixes('7(b9)').first, '7b9');
      expect(chordDbSuffixes('+').first, 'aug');
      // There is always a plain chord to fall back on.
      expect(chordDbSuffixes('7(9)').last, 'major');
      expect(chordDbSuffixes('m7').last, 'minor');
    });

    test('encontra posições reais na base chords-db', () async {
      final bundle = _DiskBundle();
      final c = await findChordShapes('C', bundle: bundle);
      expect(c, isNotNull);
      expect(c!.simplified, isFalse);
      expect(c.shapes.first.frets, [-1, 3, 2, 0, 1, 0]);

      final fSharpMinor = await findChordShapes('F#m', bundle: bundle);
      expect(fSharpMinor!.shapes, isNotEmpty);

      final bb7 = await findChordShapes('Bb7M', bundle: bundle);
      expect(bb7!.shapes, isNotEmpty);
      expect(bb7.simplified, isFalse);

      final slash = await findChordShapes('C/E', bundle: bundle);
      expect(slash!.shapes, isNotEmpty);
      expect(slash.simplified, isFalse);

      // A bass the data does not have: the chord without it, said so.
      final odd = await findChordShapes('D7(9)/F#', bundle: bundle);
      expect(odd!.shapes, isNotEmpty);
      expect(odd.simplified, isTrue);

      expect(await findChordShapes('letra', bundle: bundle), isNull);
    });

    testWidgets('mostra o desenho e muda de posição', (tester) async {
      final bundle = _DiskBundle();
      await tester.runAsync(() => findChordShapes('G', bundle: bundle));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            body: ChordShapeView(chord: 'G', bundle: bundle),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chordShapeDiagram')), findsOneWidget);
      expect(find.textContaining('Posição 1 de'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chordShapeNext')));
      await tester.pump();
      expect(find.textContaining('Posição 2 de'), findsOneWidget);
    });
  });
}
