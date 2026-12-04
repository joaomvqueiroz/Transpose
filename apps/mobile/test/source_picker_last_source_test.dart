import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:transpose_mobile/premium_branding.dart';
import 'package:transpose_mobile/source_picker.dart';

Widget _app() => MaterialApp(
  home: TransponoSourcePicker(
    studioBuilder: (key, query, factory, home) =>
        Text('studio:${home?.host ?? 'spotify'}', key: key),
  ),
);

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  testWidgets('first launch shows the start screen', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.textContaining('studio:'), findsNothing);
  });

  testWidgets('the app opens straight in the last source used', (tester) async {
    await SharedPreferencesAsync().setString(
      'transpono.lastSource',
      ListeningSource.soundCloud.name,
    );
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('studio:m.soundcloud.com'), findsOneWidget);
  });

  testWidgets('choosing a source remembers it', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('SoundCloud'));
    await tester.pumpAndSettle();
    expect(find.text('studio:m.soundcloud.com'), findsOneWidget);
    expect(
      await SharedPreferencesAsync().getString('transpono.lastSource'),
      'soundCloud',
    );
  });

  for (final size in const [Size(1170, 2532), Size(2532, 1170)]) {
    testWidgets('the choices sit under the looping wordmark at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final screen = size / 3;
      expect(find.byType(TransponoChoiceBackdrop), findsOneWidget);
      // Where the opening video leaves "Onde queres ouvir?".
      final prompt = tester.getRect(find.text('Onde queres ouvir?'));
      final videoHeight = screen.width > screen.height
          ? screen.height
          : screen.height.clamp(screen.width * 2744 / 1244, double.infinity);
      expect(prompt.top, closeTo(videoHeight * .3396, 4));
      for (final key in const [
        'pickYouTube',
        'pickYouTubeMusic',
        'pickSoundCloud',
        'pickSpotify',
      ]) {
        final tile = tester.getRect(find.byKey(Key(key)));
        expect(tile.top, greaterThan(prompt.bottom));
        expect(tile.bottom, lessThanOrEqualTo(screen.height));
        expect(tile.left, greaterThanOrEqualTo(0));
        expect(tile.right, lessThanOrEqualTo(screen.width));
      }
    });
  }
}
