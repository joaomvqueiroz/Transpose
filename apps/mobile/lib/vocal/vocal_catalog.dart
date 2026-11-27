import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../vocal_warmup.dart';
import 'youtube_links.dart';

const vocalCategories = <String>[
  'respiracao',
  'aquecimento_suave',
  'ressonancia',
  'extensao',
  'agilidade',
  'articulacao',
  'desaquecimento',
];
const vocalLevels = <String>['iniciante', 'intermediario', 'avancado'];

/// A reference video: only its id and seconds are stored; links are made
/// by youtube_links.dart.
@immutable
class VocalVideo {
  const VocalVideo({
    required this.youtubeId,
    required this.title,
    required this.channel,
    required this.language,
    required this.startSec,
    required this.endSec,
    required this.verified,
    required this.verifiedOn,
    required this.note,
  });

  factory VocalVideo.fromJson(Map<String, Object?> j) => VocalVideo(
    youtubeId: j['youtube_id'] as String? ?? '',
    title: j['titulo'] as String? ?? '',
    channel: j['canal'] as String? ?? '',
    language: j['idioma'] as String? ?? 'pt',
    startSec: (j['inicio_seg'] as num?)?.toInt() ?? 0,
    endSec: (j['fim_seg'] as num?)?.toInt(),
    verified: j['verificado'] == true,
    verifiedOn: j['verificado_em'] as String?,
    note: j['nota_curadoria'] as String? ?? '',
  );

  final String youtubeId;
  final String title;
  final String channel;
  final String language;
  final int startSec;
  final int? endSec;
  final bool verified;
  final String? verifiedOn;
  final String note;

  String get shortUrl => youtubeShortUrl(youtubeId, startSec);
  Uri get inAppUri => youtubeInAppWatchUri(youtubeId, startSec);
}

@immutable
class VocalExerciseInfo {
  const VocalExerciseInfo({
    required this.id,
    required this.name,
    required this.category,
    required this.level,
    required this.durationSec,
    required this.repetitions,
    required this.objective,
    required this.steps,
    required this.melodicPattern,
    required this.mistakes,
    required this.tips,
    required this.stopIf,
    required this.variations,
    required this.guide,
    required this.guideName,
    required this.videos,
    required this.tags,
  });

  factory VocalExerciseInfo.fromJson(Map<String, Object?> j) {
    List<String> strings(String key) => [
      for (final s in (j[key] as List?) ?? const []) s as String,
    ];
    final guideName = j['guia_melodia'] as String?;
    return VocalExerciseInfo(
      id: j['id'] as String? ?? '',
      name: j['nome'] as String? ?? '',
      category: j['categoria'] as String? ?? '',
      level: j['nivel'] as String? ?? '',
      durationSec: (j['duracao_seg'] as num?)?.toInt() ?? 0,
      repetitions: j['repeticoes'] as String? ?? '',
      objective: j['objetivo'] as String? ?? '',
      steps: strings('passo_a_passo'),
      melodicPattern: j['padrao_melodico'] as String?,
      mistakes: strings('erros_comuns'),
      tips: strings('dicas'),
      stopIf: strings('pare_se'),
      variations: strings('variacoes'),
      guideName: guideName,
      guide: guideName == null
          ? null
          : VocalExercise.values.where((e) => e.name == guideName).firstOrNull,
      videos: [
        for (final v in (j['videos'] as List?) ?? const [])
          VocalVideo.fromJson((v as Map).cast<String, Object?>()),
      ],
      tags: strings('tags'),
    );
  }

  final String id;
  final String name;
  final String category;
  final String level;
  final int durationSec;
  final String repetitions;
  final String objective;
  final List<String> steps;
  final String? melodicPattern;
  final List<String> mistakes;
  final List<String> tips;
  final List<String> stopIf;
  final List<String> variations;

  /// The app's own piano guide for this exercise ("Ouvir a melodia").
  final VocalExercise? guide;
  final String? guideName;
  final List<VocalVideo> videos;
  final List<String> tags;
}

@immutable
class VocalRoutineStep {
  const VocalRoutineStep(this.exerciseId, this.durationSec);
  final String exerciseId;
  final int durationSec;
}

@immutable
class VocalRoutine {
  const VocalRoutine({
    required this.id,
    required this.name,
    required this.icon,
    required this.totalSec,
    required this.steps,
  });

  factory VocalRoutine.fromJson(Map<String, Object?> j) => VocalRoutine(
    id: j['id'] as String? ?? '',
    name: j['nome'] as String? ?? '',
    icon: j['icone'] as String? ?? '',
    totalSec: (j['duracao_total_seg'] as num?)?.toInt() ?? 0,
    steps: [
      for (final s in (j['passos'] as List?) ?? const [])
        VocalRoutineStep(
          (s as Map)['exercicio_id'] as String? ?? '',
          (s['duracao_seg'] as num?)?.toInt() ?? 0,
        ),
    ],
  );

  final String id;
  final String name;
  final String icon;
  final int totalSec;
  final List<VocalRoutineStep> steps;
}

@immutable
class VocalCatalog {
  const VocalCatalog({
    required this.version,
    required this.updatedOn,
    required this.exercises,
    required this.routines,
  });

  factory VocalCatalog.fromJson(Map<String, Object?> j) => VocalCatalog(
    version: (j['versao'] as num?)?.toInt() ?? 0,
    updatedOn: j['atualizado_em'] as String? ?? '',
    exercises: [
      for (final e in (j['exercicios'] as List?) ?? const [])
        VocalExerciseInfo.fromJson((e as Map).cast<String, Object?>()),
    ],
    routines: [
      for (final r in (j['rotinas'] as List?) ?? const [])
        VocalRoutine.fromJson((r as Map).cast<String, Object?>()),
    ],
  );

  final int version;
  final String updatedOn;
  final List<VocalExerciseInfo> exercises;
  final List<VocalRoutine> routines;

  VocalExerciseInfo? exercise(String id) =>
      exercises.where((e) => e.id == id).firstOrNull;
}

const vocalCatalogAsset = 'assets/vocal/vocal_exercises.json';

Future<VocalCatalog>? _loaded;

/// The panel's content, read once from the app's assets.
Future<VocalCatalog> loadVocalCatalog({AssetBundle? bundle}) {
  if (bundle != null) {
    return bundle
        .loadString(vocalCatalogAsset)
        .then(
          (t) => VocalCatalog.fromJson(jsonDecode(t) as Map<String, Object?>),
        );
  }
  return _loaded ??= rootBundle
      .loadString(vocalCatalogAsset)
      .then((t) => VocalCatalog.fromJson(jsonDecode(t) as Map<String, Object?>))
      .catchError((Object e) {
        _loaded = null;
        throw e;
      });
}

final _kebab = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// Problems in the content (empty: all good). Run by the tests on every
/// change of vocal_exercises.json.
List<String> validateVocalCatalog(VocalCatalog c) {
  final problems = <String>[];
  final ids = <String>{};
  for (final e in c.exercises) {
    if (!_kebab.hasMatch(e.id)) problems.add('${e.id}: id não é kebab-case');
    if (!ids.add(e.id)) problems.add('${e.id}: id duplicado');
    if (e.name.trim().isEmpty) problems.add('${e.id}: sem nome');
    if (!vocalCategories.contains(e.category)) {
      problems.add('${e.id}: categoria inválida "${e.category}"');
    }
    if (!vocalLevels.contains(e.level)) {
      problems.add('${e.id}: nível inválido "${e.level}"');
    }
    if (e.durationSec <= 0) problems.add('${e.id}: duração inválida');
    if (e.steps.isEmpty) problems.add('${e.id}: sem passo a passo');
    if (e.stopIf.isEmpty) problems.add('${e.id}: sem pare_se');
    if (e.guideName != null && e.guide == null) {
      problems.add('${e.id}: guia_melodia desconhecido "${e.guideName}"');
    }
    for (final v in e.videos) {
      final where = '${e.id} / ${v.youtubeId}';
      if (!isYoutubeId(v.youtubeId)) {
        problems.add('$where: youtube_id inválido');
      }
      if (v.startSec < 0) problems.add('$where: inicio_seg negativo');
      if (v.endSec != null && v.endSec! <= v.startSec) {
        problems.add('$where: fim_seg tem de ser maior que inicio_seg');
      }
      if (v.verified && (v.verifiedOn == null || v.verifiedOn!.isEmpty)) {
        problems.add('$where: verificado sem verificado_em');
      }
    }
  }
  for (final e in c.exercises) {
    for (final v in e.variations) {
      if (!ids.contains(v)) problems.add('${e.id}: variação inexistente "$v"');
    }
  }
  final routineIds = <String>{};
  for (final r in c.routines) {
    if (!routineIds.add(r.id)) problems.add('${r.id}: rotina duplicada');
    if (r.steps.isEmpty) problems.add('${r.id}: rotina sem passos');
    var sum = 0;
    for (final s in r.steps) {
      sum += s.durationSec;
      if (!ids.contains(s.exerciseId)) {
        problems.add('${r.id}: exercicio_id inexistente "${s.exerciseId}"');
      }
    }
    if (sum != r.totalSec) {
      problems.add(
        '${r.id}: soma $sum s diferente de duracao_total_seg ${r.totalSec}',
      );
    }
  }
  return problems;
}
