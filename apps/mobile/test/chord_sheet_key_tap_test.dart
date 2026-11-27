import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:transpose_mobile/chord_sheet.dart';
import 'package:transpose_mobile/chord_tools.dart';
import 'package:transpose_mobile/player_chord_sheet.dart';
import 'package:transpose_mobile/player_panel_model.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Widget app(ChordSheetStore store, PlayerPanelModel model) => MaterialApp(
    theme: ThemeData.dark(),
    home: Scaffold(
      body: SingleChildScrollView(
        child: PlayerChordSheet(model: model, sourceKey: '', store: store),
      ),
    ),
  );

  String keyLabel(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const Key('playerChordKey')))
      .textSpan!
      .toPlainText();

  testWidgets('a cifra mostra o tom e ele acompanha os botões ±', (
    tester,
  ) async {
    final store = ChordSheetStore()
      ..temporarySheet = const ChordSheet(
        notes: 'G       D       Em      C\nletra da música\nG   D   G',
      );
    await tester.pumpWidget(app(store, _Model()));
    await tester.pumpAndSettle();
    expect(keyLabel(tester), 'Tom: G');
    await tester.tap(find.byKey(const Key('playerChordPitchUp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('playerChordPitchUp')));
    await tester.pumpAndSettle();
    expect(keyLabel(tester), 'Tom: A');
  });

  testWidgets('sem acordes suficientes fica o texto «Tom da cifra»', (
    tester,
  ) async {
    final store = ChordSheetStore()
      ..temporarySheet = const ChordSheet(notes: 'C\nsó uma linha');
    await tester.pumpWidget(app(store, _Model()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('playerChordKey')), findsNothing);
    expect(find.text('Tom da cifra'), findsOneWidget);
  });

  testWidgets('tocar num acorde abre o desenho dele', (tester) async {
    final store = ChordSheetStore()
      ..temporarySheet = const ChordSheet(
        notes: 'Am      F       C       G\nletra\nAm  F  G  Am',
      );
    await tester.pumpWidget(app(store, _Model()));
    await tester.pumpAndSettle();
    // The first letters of the first line: the "Am".
    await tester.tapAt(
      tester.getTopLeft(find.byType(EditableText)) + const Offset(5, 10),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ChordShapeView), findsOneWidget);
    // The chord data is read from the app's assets (real I/O).
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.byKey(const Key('chordShapeName')).evaluate().isNotEmpty) break;
    }
    expect(find.byKey(const Key('chordShapeName')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('chordShapeName'))).data,
      'Am',
    );
  });

  test('encontra o acorde na posição tocada', () {
    const text = 'Am      F7M     C\nletra Am aqui\ncanta [G]comigo';
    expect(playerChordAt(text, 0), 'Am');
    expect(playerChordAt(text, 2), 'Am');
    expect(playerChordAt(text, 9), 'F7M');
    expect(playerChordAt(text, 5), isNull); // the spaces between
    // "Am" inside the lyrics is a word, not a chord.
    expect(playerChordAt(text, text.indexOf('Am aqui') + 1), isNull);
    expect(playerChordAt(text, text.indexOf('[G]') + 1), 'G');
  });
}

class _Model extends PlayerPanelModel {
  @override
  bool get loaded => true;
  @override
  bool get busy => false;
  @override
  bool canPitch = false;
  @override
  String get title => 'Música de estudo';
  @override
  double pitch = 0;
  @override
  Future<void> changePitch(double value) async {
    pitch = value;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
