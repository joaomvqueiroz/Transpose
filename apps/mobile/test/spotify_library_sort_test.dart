import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:transpose_mobile/spotify_library.dart';
import 'package:transpose_mobile/spotify_library_view.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  testWidgets('a biblioteca ordena por Recentes ou Alfabética e mostra em grelha', (
    WidgetTester tester,
  ) async {
    final store = SpotifyLibraryStore();
    // Saved one after another (the store queues them itself).
    for (final String name in <String>['Bravo', 'Alfa', 'Charlie']) {
      store.add(
        SpotifyLibraryItem(
          kind: SpotifyLibraryKind.artist,
          name: name,
          url: 'https://open.spotify.com/artist/${name.toLowerCase()}',
        ),
      ).ignore();
      await tester.pump();
    }
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyLibraryView(store: store, onOpen: (_) {}),
      ),
    );
    await tester.pump();
    expect(find.text('Sua Biblioteca'), findsOneWidget);
    expect(find.text('Recentes'), findsOneWidget);
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    // Recentes: the last saved first.
    expect(y('Charlie') < y('Alfa'), isTrue);
    await tester.tap(find.byKey(const Key('spotifyLibrarySort')));
    await tester.pump();
    expect(find.text('Alfabética'), findsOneWidget);
    expect(y('Alfa') < y('Bravo') && y('Bravo') < y('Charlie'), isTrue);
    await tester.tap(find.byKey(const Key('spotifyLibraryGrid')));
    await tester.pump();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('Alfa'), findsOneWidget);
  });
}
