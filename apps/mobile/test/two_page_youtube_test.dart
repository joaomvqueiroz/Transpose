import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:transpose_mobile/home_button_visibility.dart';
import 'package:transpose_mobile/last_song.dart';
import 'package:transpose_mobile/player_presets.dart';
import 'package:transpose_mobile/studio_appearance.dart';
import 'package:transpose_mobile/studio_visual_app.dart';
import 'package:transpose_mobile/youtube_browser.dart';

import 'fake_youtube_session.dart';

/// The browse page draws its own text, so the two pages can be told apart.
class _BrowseSession extends FakeYouTubeSession {
  @override
  Widget buildView() => const Center(child: Text('Página de pesquisa'));
}

/// Counts the pointer events that reach the player page.
class _PointerCountingSession extends FakeYouTubeSession {
  int downs = 0, ups = 0, cancels = 0;

  @override
  Widget buildView() => Listener(
    key: const Key('playerPointerSurface'),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) => downs++,
    onPointerUp: (_) => ups++,
    onPointerCancel: (_) => cancels++,
    child: const ColoredBox(color: Colors.black),
  );
}

class _InteractivePlayerSession extends FakeYouTubeSession {
  int videoTaps = 0;
  int watches = 0;

  @override
  Future<void> playWatch(Uri watch) async {
    watches++;
    startedUri = watch;
  }

  @override
  Widget buildView() => GestureDetector(
    key: const Key('playerPageTapTarget'),
    onTap: () => videoTaps++,
    child: const ColoredBox(color: Colors.black),
  );
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets(
    'mini player: com a página de tamanho fixo, só a área do vídeo fica nele',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final browse = _BrowseSession();
      final player = _InteractivePlayerSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();
      browse.onOpenRequest!(
        Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'}),
      );
      await tester.pumpAndSettle();
      player.state = const YouTubeMediaState(
        videoId: 'abcdefghijk',
        title: 'Música',
        hasVideo: true,
        playing: true,
        duration: 200,
      );
      player.notifyListeners();
      await tester.pumpAndSettle();
      player.onMinimizeRequest!();
      await tester.pumpAndSettle();
      final page = find.byKey(const Key('playerPageTapTarget'));
      const double width = 1179 / 3;
      expect(tester.getSize(page), const Size(width, 2556 / 3));

      player.pageSizeKept.value = true;
      await tester.pump();
      expect(tester.getSize(page), const Size(width, width * 9 / 16));

      // Leaving the mini player gives the page its full size first.
      player.pageSizeKept.value = false;
      await tester.pump();
      expect(tester.getSize(page), const Size(width, 2556 / 3));
    },
  );

  testWidgets('escolher um vídeo abre-o com os ajustes já abertos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final browse = _BrowseSession();
    final player = _InteractivePlayerSession();
    await tester.pumpWidget(
      StudioVisualApp(
        openSearchWhenEmpty: true,
        youtubeSessionFactory: () => player,
        browseSessionFactory: () => browse,
      ),
    );
    await tester.pumpAndSettle();
    browse.onOpenRequest!(
      Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'}),
    );
    await tester.pumpAndSettle();
    player.state = const YouTubeMediaState(
      videoId: 'abcdefghijk',
      title: 'Música',
      hasVideo: true,
      playing: true,
      duration: 200,
    );
    player.notifyListeners();
    await tester.pumpAndSettle();
    // The adjustments' tabs are up.
    expect(find.byKey(const Key('unifiedSectionchords')), findsOneWidget);
    // Back closes them first, then shrinks the video back to the search.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unifiedSectionchords')), findsNothing);
  });

  testWidgets(
    'duas páginas: escolher outra vez o vídeo que já toca não o recomeça',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final browse = _BrowseSession();
      final player = _InteractivePlayerSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();
      final watch = Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'});
      browse.onOpenRequest!(watch);
      await tester.pumpAndSettle();
      player.state = const YouTubeMediaState(
        videoId: 'abcdefghijk',
        title: 'Música',
        hasVideo: true,
        playing: true,
        duration: 200,
      );
      player.notifyListeners();
      await tester.pumpAndSettle();
      player.onMinimizeRequest!();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appMiniPlayer')), findsOneWidget);

      browse.onOpenRequest!(watch);
      await tester.pumpAndSettle();
      expect(player.watches, 0);
      expect(find.byKey(const Key('appMiniPlayer')), findsNothing);
      expect(find.text('Página de pesquisa'), findsNothing);

      // Another video does load.
      player.onMinimizeRequest!();
      await tester.pumpAndSettle();
      browse.onOpenRequest!(
        Uri.https('m.youtube.com', '/watch', {'v': 'zyxwvutsrqp'}),
      );
      await tester.pumpAndSettle();
      expect(player.watches, 1);
    },
  );

  testWidgets(
    'duas páginas: voltar enquanto o vídeo carrega volta à pesquisa',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final browse = _BrowseSession();
      final player = _InteractivePlayerSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();
      browse.onOpenRequest!(
        Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'}),
      );
      await tester.pumpAndSettle();
      // Still loading: no video reported yet.
      expect(find.text('Página de pesquisa'), findsNothing);
      // The first back closes the adjustments the video opened with.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Página de pesquisa'), findsOneWidget);
    },
  );

  testWidgets(
    'duas páginas: pesquisar no leitor abre os resultados na pesquisa e o vídeo continua',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final browse = _BrowseSession();
      final player = _InteractivePlayerSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();
      browse.onOpenRequest!(
        Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'}),
      );
      await tester.pumpAndSettle();
      player.state = const YouTubeMediaState(
        videoId: 'abcdefghijk',
        title: 'Música',
        hasVideo: true,
        playing: true,
        duration: 200,
      );
      player.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('Página de pesquisa'), findsNothing);

      // Each search typed in the player page goes to the browse page.
      for (final query in ['eu te busco', 'promessas']) {
        player.onSearchRequest!(query);
        await tester.pumpAndSettle();
        expect(browse.lastQuery, query);
        expect(find.text('Página de pesquisa'), findsOneWidget);
        expect(find.byKey(const Key('appMiniPlayer')), findsOneWidget);
        expect(player.commands.where((c) => c.$1 == 'pause'), isEmpty);
        // Back to the full player for the next one.
        await tester.tapAt(
          tester.getCenter(find.byKey(const Key('appMiniPlayerTouch'))) +
              const Offset(0, 20),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('appMiniPlayer')), findsNothing);
      }
    },
  );

  testWidgets(
    'duas páginas: escolher na pesquisa toca no leitor, encolher mostra a pesquisa',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final browse = _BrowseSession();
      final player = _InteractivePlayerSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();

      // The studio opens on the browse page; the player has no page yet.
      expect(browse.browseOnly, isTrue);
      expect(browse.startedUri, Uri.https('m.youtube.com', '/'));
      expect(find.text('Página de pesquisa'), findsOneWidget);
      expect(player.startedUri, isNull);

      // A video chosen in the browse page plays in the player page.
      final watch = Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'});
      browse.onOpenRequest!(watch);
      await tester.pumpAndSettle();
      expect(player.startedUri, watch);
      player.state = const YouTubeMediaState(
        videoId: 'abcdefghijk',
        title: 'Música',
        hasVideo: true,
        playing: true,
        duration: 200,
      );
      player.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('Página de pesquisa'), findsNothing);
      expect(player.appMini, isTrue);

      // Dragging the video down shrinks it over the browse page, still playing.
      player.onMinimizeRequest!();
      await tester.pumpAndSettle();
      expect(find.text('Página de pesquisa'), findsOneWidget);
      expect(find.byKey(const Key('appMiniPlayer')), findsOneWidget);
      expect(player.appMiniSurface, isTrue);
      expect(player.commands.where((c) => c.$1 == 'pause'), isEmpty);
      expect(browse.publishesPageState, isTrue);
      expect(player.publishesPageState, isFalse);

      // Only two buttons on it, like the YouTube app: pause and close.
      expect(find.byKey(const Key('appMiniPlayerPause')), findsOneWidget);
      expect(find.byKey(const Key('appMiniPlayerClose')), findsOneWidget);
      expect(find.byKey(const Key('appMiniPlayerExpand')), findsNothing);
      await tester.tap(find.byKey(const Key('appMiniPlayerPause')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appMiniPlayer')), findsOneWidget);

      // The scaled mini-player surface never forwards native hit coordinates.
      // Tapping it anywhere else restores the full-size WebView before
      // YouTube gets touches.
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('appMiniPlayerTouch'))) +
            const Offset(0, 20),
      );
      await tester.pumpAndSettle();
      expect(player.videoTaps, 0);
      expect(find.byKey(const Key('appMiniPlayer')), findsNothing);
      expect(player.appMiniSurface, isFalse);
      expect(find.text('Página de pesquisa'), findsNothing);

      // It can be minimized again, dragged and settled against a side.
      player.onMinimizeRequest!();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appMiniPlayer')), findsOneWidget);

      final mini = find.byKey(const Key('appMiniPlayerTouch'));
      final before = tester.getTopLeft(mini);
      await tester.drag(mini, const Offset(-250, -200));
      await tester.pumpAndSettle();
      final after = tester.getTopLeft(mini);
      expect(after.dx, closeTo(12, 0.5));
      expect(after.dy, lessThan(before.dy));

      // After three seconds the two buttons are hollow, after three more
      // they are gone: the first tap then only brings them back.
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('appMiniPlayerTouch'))) +
            const Offset(0, 20),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appMiniPlayer')), findsOneWidget);
      expect(find.text('Página de pesquisa'), findsOneWidget);

      // Its "x" pauses the video and takes the small window away; the
      // browse page stays.
      await tester.tap(find.byKey(const Key('appMiniPlayerClose')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appMiniPlayer')), findsNothing);
      expect(find.text('Página de pesquisa'), findsOneWidget);
      expect(player.commands.where((c) => c.$1 == 'pause'), isNotEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'encolher espera o dedo levantar: o leitor nunca muda de sítio a meio de um toque',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final browse = _BrowseSession();
      final player = _PointerCountingSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();
      browse.onOpenRequest!(
        Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'}),
      );
      await tester.pumpAndSettle();
      player.state = const YouTubeMediaState(
        videoId: 'abcdefghijk',
        title: 'Música',
        hasVideo: true,
        playing: true,
        duration: 200,
      );
      player.notifyListeners();
      await tester.pumpAndSettle();
      final mini = find.byKey(const Key('appMiniPlayer'));
      final surface = find.byKey(const Key('playerPointerSurface'));

      for (var cycle = 0; cycle < 6; cycle++) {
        // The finger goes down on the video and drags; the page asks for
        // the mini player while it is still down.
        final at = tester.getTopLeft(surface) + const Offset(120, 120);
        final gesture = await tester.startGesture(at);
        await gesture.moveBy(const Offset(0, 90));
        player.onMinimizeRequest!();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(mini, findsNothing, reason: 'ciclo $cycle: dedo ainda em baixo');
        expect(player.downs - player.ups - player.cancels, 1);

        // Odd cycles end with a cancelled gesture instead of a lift.
        if (cycle.isOdd) {
          await gesture.cancel();
        } else {
          await gesture.up();
        }
        await tester.pumpAndSettle();
        expect(mini, findsOneWidget, reason: 'ciclo $cycle: encolhe ao largar');
        expect(
          player.downs,
          player.ups + player.cancels,
          reason: 'ciclo $cycle: o leitor recebeu o fim do toque',
        );

        // Restore and check a plain tap reaches the player again.
        await tester.tapAt(
          tester.getCenter(find.byKey(const Key('appMiniPlayerTouch'))) +
              const Offset(0, 20),
        );
        await tester.pumpAndSettle();
        expect(mini, findsNothing);
        final before = player.ups;
        await tester.tapAt(tester.getTopLeft(surface) + const Offset(120, 120));
        await tester.pumpAndSettle();
        expect(player.ups, before + 1, reason: 'ciclo $cycle: toque chega');
        expect(mini, findsNothing, reason: 'ciclo $cycle: pedido já consumido');
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'na barra do YouTube os ajustes abrem pelo botão redondo do meio',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      addTearDown(() => pageYouTubeBars.value = null);
      final browse = _BrowseSession();
      final player = FakeYouTubeSession();
      await tester.pumpWidget(
        StudioVisualApp(
          openSearchWhenEmpty: true,
          youtubeSessionFactory: () => player,
          browseSessionFactory: () => browse,
        ),
      );
      await tester.pumpAndSettle();

      // Before the page reports its bars (still loading): no button yet.
      expect(find.byKey(const Key('visualMainAdjustments')), findsNothing);
      expect(find.byKey(const Key('barOpenAdjustments')), findsNothing);

      // A page without the site's bottom bar: the usual wide button.
      pageYouTubeBars.value = (
        pivot: null,
        pivotX: null,
        topFree: true,
        topRight: 48,
        hidden: false,
        topAway: false,
        homeInPage: false,
        searching: false,
        shorts: false,
        music: false,
        avatar: '',
        tab: '',
        dark: true,
        top: null,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('visualMainAdjustments')), findsOneWidget);
      expect(find.byKey(const Key('barOpenAdjustments')), findsNothing);

      // The page reports its bottom bar: the round button sits in its middle.
      pageYouTubeBars.value = (
        pivot: 24,
        pivotX: 240,
        topFree: true,
        topRight: 48,
        hidden: false,
        topAway: false,
        homeInPage: false,
        searching: false,
        shorts: false,
        music: false,
        avatar: '',
        tab: '',
        dark: true,
        top: null,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('visualMainAdjustments')), findsNothing);
      final button = find.byKey(const Key('barOpenAdjustments'));
      expect(button, findsOneWidget);
      final viewport = tester.getRect(
        find.byKey(const Key('youtubeBrowserViewport')),
      );
      final centre = tester.getCenter(button);
      expect(centre.dx - viewport.left, closeTo(240, 0.5));
      expect(viewport.bottom - centre.dy, closeTo(24, 0.5));

      // Scrolled down: the bars slide away and the button goes with them;
      // the round arrow takes over while no bar is on screen.
      pageYouTubeBars.value = (
        pivot: 24,
        pivotX: 240,
        topFree: true,
        topRight: 48,
        hidden: true,
        topAway: false,
        homeInPage: false,
        searching: false,
        shorts: false,
        music: false,
        avatar: '',
        tab: '',
        dark: true,
        top: null,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('barOpenAdjustments')), findsNothing);
      expect(find.byKey(const Key('visualMainAdjustments')), findsNothing);
      expect(
        find.byKey(const Key('visualOpenAdjustmentsCompact')),
        findsOneWidget,
      );
      pageYouTubeBars.value = (
        pivot: 24,
        pivotX: 240,
        topFree: true,
        topRight: 48,
        hidden: false,
        topAway: false,
        homeInPage: false,
        searching: false,
        shorts: false,
        music: false,
        avatar: '',
        tab: '',
        dark: true,
        top: null,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('visualOpenAdjustmentsCompact')),
        findsNothing,
      );

      // The button shows once the page's bar has slid into place.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // No video chosen yet: the adjustments open all the same, saying
      // where the video or song will be.
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjustmentsNoMedia')), findsOneWidget);
      expect(find.text('Selecione um vídeo ou música'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Closed again with nothing chosen: back to the video list (it used to
      // leave "Escolha a sua música" with no way back to YouTube).
      final close = find.byKey(const Key('visualCloseAdjustments'));
      final compact = find.byKey(const Key('visualCloseAdjustmentsCompact'));
      await tester.tap(
        close.evaluate().isNotEmpty ? close.first : compact.first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjustmentsNoMedia')), findsNothing);
      expect(find.text('Escolha a sua música'), findsNothing);
      expect(find.text('Página de pesquisa'), findsOneWidget);
      expect(browse.publishesPageState, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tema escuro/claro é propagado às duas páginas YouTube', (
    tester,
  ) async {
    final browse = _BrowseSession();
    final player = FakeYouTubeSession();
    Widget home(StudioAppearanceMode mode) => MaterialApp(
      home: StudioVisualHome(
        openSearchWhenEmpty: true,
        youtubeSessionFactory: () => player,
        browseSessionFactory: () => browse,
        appearance: StudioAppearance(mode: mode),
      ),
    );

    await tester.pumpWidget(home(StudioAppearanceMode.dark));
    await tester.pumpAndSettle();
    expect(browse.appearanceModes, contains(StudioAppearanceMode.dark));

    browse.onOpenRequest!(
      Uri.https('m.youtube.com', '/watch', {'v': 'abcdefghijk'}),
    );
    await tester.pumpAndSettle();
    expect(player.appearanceModes, contains(StudioAppearanceMode.dark));

    await tester.pumpWidget(home(StudioAppearanceMode.light));
    await tester.pumpAndSettle();
    expect(browse.appearanceModes.last, StudioAppearanceMode.light);
    expect(player.appearanceModes.last, StudioAppearanceMode.light);
  });

  testWidgets('sem a fábrica da segunda página fica tudo numa só', (
    tester,
  ) async {
    final player = FakeYouTubeSession();
    await tester.pumpWidget(
      StudioVisualApp(
        openSearchWhenEmpty: true,
        youtubeSessionFactory: () => player,
      ),
    );
    await tester.pumpAndSettle();
    expect(player.browseOnly, isFalse);
    expect(player.startedUri, isNotNull);
  });

  group('oferta «Continuar» da última música', () {
    const PlayerPreset song = PlayerPreset(
      id: '1',
      name: 'Teu Reino',
      title: 'Teu Reino',
      sourceId: 'aqz-KE-bpKQ',
      locator: 'aqz-KE-bpKQ',
      youtube: true,
      pitch: 0,
      speed: 1,
      positionMs: 0,
    );

    Widget studio(Key key) => MaterialApp(
      home: StudioVisualHome(
        key: key,
        openSearchWhenEmpty: true,
        youtubeSessionFactory: FakeYouTubeSession.new,
        browseSessionFactory: _BrowseSession.new,
      ),
    );

    testWidgets('desaparece sozinha ao fim dos seus 8 segundos', (
      tester,
    ) async {
      await tester.runAsync(() => LastSong().remember(song, 'm.youtube.com'));
      await tester.pumpWidget(studio(const Key('a')));
      await tester.pump(const Duration(seconds: 5));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Continuar «Teu Reino»?'), findsOneWidget);
      // A snack bar with a button stays forever unless told otherwise.
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(find.text('Continuar «Teu Reino»?'), findsNothing);
    });

    testWidgets('sai com o estúdio (outra fonte escolhida)', (tester) async {
      await tester.runAsync(() => LastSong().remember(song, 'm.youtube.com'));
      await tester.pumpWidget(studio(const Key('a')));
      await tester.pump(const Duration(seconds: 5));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Continuar «Teu Reino»?'), findsOneWidget);
      // The studio goes (as when Spotify is chosen); the app's root
      // messenger stays, and the offer must not stay over the next screen.
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Outra fonte'))),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Continuar «Teu Reino»?'), findsNothing);
    });
  });
}
