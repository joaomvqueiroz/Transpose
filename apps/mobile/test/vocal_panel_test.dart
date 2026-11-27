import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:transpose_mobile/vocal/vocal_catalog.dart';
import 'package:transpose_mobile/vocal/vocal_pages.dart';
import 'package:transpose_mobile/vocal/vocal_practice.dart';
import 'package:transpose_mobile/vocal/youtube_links.dart';

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(await File(key).readAsBytes());
}

VocalCatalog _catalog() => VocalCatalog.fromJson(
  jsonDecode(File(vocalCatalogAsset).readAsStringSync())
      as Map<String, Object?>,
);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('links do YouTube', () {
    test('lê todos os formatos colados', () {
      const id = 'ccYEjUPNQ7w';
      final cases = <String, int?>{
        'https://www.youtube.com/watch?v=$id': null,
        'https://www.youtube.com/watch?v=$id&t=76': 76,
        'https://www.youtube.com/watch?v=$id&t=76s': 76,
        'https://www.youtube.com/watch?v=$id&t=1m16s': 76,
        'https://www.youtube.com/watch?v=$id&t=1h2m3s': 3723,
        'https://youtu.be/$id?t=76': 76,
        'https://youtu.be/$id?si=abc&t=90': 90,
        'https://m.youtube.com/watch?v=$id&list=PL123&t=5s': 5,
        'https://www.youtube.com/shorts/$id': null,
        'https://www.youtube.com/embed/$id?start=76': 76,
        'youtube.com/watch?v=$id&pp=xyz': null,
        'https://music.youtube.com/watch?v=$id': null,
        'https://www.youtube.com/watch?v=$id#t=1m16s': 76,
      };
      for (final entry in cases.entries) {
        final parsed = parseYoutubeUrl(entry.key);
        expect(parsed?.id, id, reason: entry.key);
        expect(parsed?.startSec, entry.value, reason: entry.key);
      }
    });

    test('rejeita entradas inválidas', () {
      for (final bad in [
        '',
        'texto qualquer',
        'https://vimeo.com/123',
        'https://www.youtube.com/watch?v=curto',
        'https://www.youtube.com/channel/UC123',
        'https://youtu.be/',
      ]) {
        expect(parseYoutubeUrl(bad), isNull, reason: bad);
      }
    });

    test('gera as URLs só com segundos inteiros', () {
      expect(
        youtubeWatchUrl('ccYEjUPNQ7w', 76),
        'https://www.youtube.com/watch?v=ccYEjUPNQ7w&t=76s',
      );
      expect(
        youtubeShortUrl('ccYEjUPNQ7w', 76),
        'https://youtu.be/ccYEjUPNQ7w?t=76',
      );
      expect(youtubeShortUrl('ccYEjUPNQ7w'), 'https://youtu.be/ccYEjUPNQ7w');
      expect(
        youtubeEmbedUrl('ccYEjUPNQ7w', startSec: 76, endSec: 104),
        'https://www.youtube.com/embed/ccYEjUPNQ7w?start=76&end=104',
      );
      expect(
        youtubeEmbedUrl('ccYEjUPNQ7w', startSec: 76, endSec: 10),
        'https://www.youtube.com/embed/ccYEjUPNQ7w?start=76',
      );
      expect(
        youtubeInAppWatchUri('ccYEjUPNQ7w', 76).toString(),
        'https://m.youtube.com/watch?v=ccYEjUPNQ7w&t=76s',
      );
    });

    test('formata o tempo', () {
      expect(formatVideoTime(0), '0:00');
      expect(formatVideoTime(76), '1:16');
      expect(formatVideoTime(135), '2:15');
      expect(formatVideoTime(3723), '1:02:03');
      expect(spokenVideoTime(135), '2 minutos e 15 segundos');
      expect(spokenVideoTime(60), '1 minuto');
      expect(spokenVideoTime(1), '1 segundo');
    });
  });

  group('conteúdo', () {
    test('o JSON passa no validador', () {
      final c = _catalog();
      expect(validateVocalCatalog(c), isEmpty);
      expect(c.exercises.length, greaterThanOrEqualTo(18));
      expect(c.routines.map((r) => r.id), [
        'aquecimento-rapido',
        'aquecimento-completo',
        'desaquecimento',
        'antes-do-ensaio',
      ]);
    });

    test('todo vídeo verificado tem data e trecho válido', () {
      for (final e in _catalog().exercises) {
        for (final v in e.videos) {
          expect(v.verified, isTrue, reason: '${e.id} ${v.youtubeId}');
          expect(v.verifiedOn, isNotNull);
          expect(v.endSec, greaterThan(v.startSec));
        }
      }
    });

    test('o validador encontra os erros', () {
      final bad = VocalCatalog.fromJson({
        'versao': 1,
        'exercicios': [
          {
            'id': 'a',
            'nome': 'A',
            'categoria': 'nada',
            'nivel': 'mestre',
            'duracao_seg': 60,
            'passo_a_passo': ['x'],
            'pare_se': [],
            'videos': [
              {'youtube_id': 'curto', 'inicio_seg': 10, 'fim_seg': 5},
            ],
          },
          {
            'id': 'a',
            'nome': 'A',
            'categoria': 'respiracao',
            'nivel': 'iniciante',
            'duracao_seg': 60,
            'passo_a_passo': ['x'],
            'pare_se': ['dor'],
          },
        ],
        'rotinas': [
          {
            'id': 'r',
            'duracao_total_seg': 100,
            'passos': [
              {'exercicio_id': 'nao-existe', 'duracao_seg': 60},
            ],
          },
        ],
      });
      final problems = validateVocalCatalog(bad).join('\n');
      expect(problems, contains('id duplicado'));
      expect(problems, contains('categoria inválida'));
      expect(problems, contains('nível inválido'));
      expect(problems, contains('sem pare_se'));
      expect(problems, contains('youtube_id inválido'));
      expect(problems, contains('fim_seg'));
      expect(problems, contains('exercicio_id inexistente'));
      expect(problems, contains('soma 60 s'));
    });
  });

  group('rotina guiada', () {
    VocalRoutine routine() => const VocalRoutine(
      id: 'r',
      name: 'R',
      icon: '',
      totalSec: 30,
      steps: [VocalRoutineStep('a', 10), VocalRoutineStep('b', 20)],
    );

    test('avança, volta, pausa e termina', () {
      final run = VocalRoutineRun(routine());
      var changes = 0;
      run.onStepChanged = () => changes++;
      run.tick(5);
      expect(run.progress, 0, reason: 'parada não conta');
      run.start();
      run.tick(5);
      expect(run.progress, closeTo(5 / 30, 1e-9));
      run.tick(5);
      expect(run.index, 1);
      expect(changes, 1);
      run.pause();
      run.tick(50);
      expect(run.index, 1);
      run.previous();
      expect(run.index, 0);
      run.next();
      run.next();
      expect(run.finished, isTrue);
      expect(run.progress, 1);
    });

    test('termina sozinha quando o tempo acaba', () {
      final run = VocalRoutineRun(routine())..start();
      run.tick(10);
      run.tick(20);
      expect(run.finished, isTrue);
      expect(run.running, isFalse);
      expect(run.elapsedTotal, 30);
    });
  });

  group('histórico', () {
    test('dias seguidos e minutos da semana', () async {
      final h = VocalPracticeHistory();
      await h.load();
      final now = DateTime(2026, 11, 27, 20); // sexta-feira
      for (final d in [0, 1, 2, 4]) {
        await h.add(
          VocalPracticeLog(
            kind: 'rotina',
            refId: 'r',
            startedAt: now.subtract(Duration(days: d)),
            durationSec: 300,
            completed: true,
          ),
        );
      }
      expect(h.streak(now: now), 3);
      // Monday 23/11 to Friday 27/11: days 0, 1, 2 and 4 → 20 min.
      expect(h.weekMinutes(now: now), 20);
      final again = VocalPracticeHistory();
      await again.load();
      expect(again.logs, hasLength(4));
    });
  });

  group('telas', () {
    testWidgets('abre um exercício e o botão leva ao vídeo no segundo certo', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final bundle = _DiskBundle();
      VocalVideo? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    opened = await Navigator.of(context).push<VocalVideo>(
                      MaterialPageRoute(
                        builder: (_) => VocalExercisesPage(bundle: bundle),
                      ),
                    );
                  },
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.byKey(const Key('vocalPanelList')).evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.byKey(const Key('vocalDisclaimer')), findsOneWidget);
      expect(
        find.byKey(const Key('vocalRoutine_aquecimento-rapido')),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('vocalSearch')), 'escala');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vocalExercise_escala-5-notas')));
      await tester.pumpAndSettle();
      final go = find.byKey(const Key('vocalGoToVideo_0'));
      expect(go, findsOneWidget);
      expect(find.text('▶ Ir para o vídeo · 9:40'), findsOneWidget);
      await tester.tap(go);
      await tester.pumpAndSettle();
      expect(opened?.youtubeId, 'ccYEjUPNQ7w');
      expect(opened?.startSec, 580);
      expect(
        opened?.inAppUri.toString(),
        'https://m.youtube.com/watch?v=ccYEjUPNQ7w&t=580s',
      );
    });

    testWidgets('exercício sem vídeo não mostra o botão', (tester) async {
      final c = _catalog();
      final e = c.exercise('arpejo-1358')!;
      expect(e.videos, isEmpty);
      await tester.pumpWidget(
        MaterialApp(
          home: VocalExerciseDetailPage(
            exercise: e,
            catalog: c,
            history: VocalPracticeHistory(),
          ),
        ),
      );
      expect(find.byKey(const Key('vocalGoToVideo_0')), findsNothing);
      expect(find.textContaining('Ir para o vídeo'), findsNothing);
      // The warning box is there, further down.
      await tester.scrollUntilVisible(
        find.byKey(const Key('vocalStopIf')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('vocalStopIf')), findsOneWidget);
    });
  });
}
