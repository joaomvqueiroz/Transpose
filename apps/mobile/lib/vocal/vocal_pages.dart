import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../study_tools.dart' show VocalGuideButton;
import 'vocal_catalog.dart';
import 'vocal_practice.dart';
import 'vocal_strings.dart';
import 'youtube_links.dart';

/// What the panel hands back to the studio: a reference video to open in
/// the app's own player, at its second, with an A–B loop on the excerpt.
typedef VocalVideoRequest = VocalVideo;

const _categoryIcons = <String, IconData>{
  'respiracao': Icons.air,
  'aquecimento_suave': Icons.waves,
  'ressonancia': Icons.graphic_eq,
  'extensao': Icons.height,
  'agilidade': Icons.speed,
  'articulacao': Icons.record_voice_over_outlined,
  'desaquecimento': Icons.bedtime_outlined,
};
const _categoryColors = <String, Color>{
  'respiracao': Color(0xFF5CA9FF),
  'aquecimento_suave': Color(0xFF5DD47A),
  'ressonancia': Color(0xFFB695F5),
  'extensao': Color(0xFFFFD34F),
  'agilidade': Color(0xFFFF8A65),
  'articulacao': Color(0xFFF48FC7),
  'desaquecimento': Color(0xFF80CBC4),
};
const _routineIcons = <String, String>{
  'rapido': '⚡',
  'completo': '🎤',
  'desaquecimento': '🌙',
  'ensaio': '⛪',
};

/// 60 → "1 min", 90 → "1 min 30 s", 45 → "45 s" (90 s showed as "2 min").
String _minutesLabel(int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  if (m == 0) return '$s s';
  return s == 0 ? VocalStrings.minutes(m) : '${VocalStrings.minutes(m)} $s s';
}

/// Opens the panel; a returned video is to be opened in the player.
Future<VocalVideoRequest?> openVocalExercises(
  BuildContext context, {
  Future<void> Function()? beforePlay,
  VocalPracticeHistory? history,
}) => Navigator.of(context).push<VocalVideoRequest>(
  MaterialPageRoute(
    builder: (_) =>
        VocalExercisesPage(beforePlay: beforePlay, history: history),
  ),
);

class VocalExercisesPage extends StatefulWidget {
  const VocalExercisesPage({
    super.key,
    this.beforePlay,
    this.history,
    this.bundle,
  });

  final Future<void> Function()? beforePlay;
  final VocalPracticeHistory? history;
  final AssetBundle? bundle;

  @override
  State<VocalExercisesPage> createState() => _VocalExercisesPageState();
}

class _VocalExercisesPageState extends State<VocalExercisesPage> {
  late final VocalPracticeHistory _history =
      widget.history ?? VocalPracticeHistory();
  late Future<VocalCatalog> _catalog = loadVocalCatalog(bundle: widget.bundle);
  String? _category;
  String? _level;
  int? _maxDuration;
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_history.load());
  }

  @override
  void dispose() {
    if (widget.history == null) _history.dispose();
    super.dispose();
  }

  bool _matches(VocalExerciseInfo e) {
    if (_category != null && e.category != _category) return false;
    if (_level != null && e.level != _level) return false;
    if (_maxDuration != null && e.durationSec > _maxDuration!) return false;
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !e.name.toLowerCase().contains(q) &&
        !e.tags.any((t) => t.contains(q))) {
      return false;
    }
    return true;
  }

  Future<void> _openExercise(VocalCatalog c, VocalExerciseInfo e) async {
    final video = await Navigator.of(context).push<VocalVideoRequest>(
      MaterialPageRoute(
        builder: (_) => VocalExerciseDetailPage(
          exercise: e,
          catalog: c,
          history: _history,
          beforePlay: widget.beforePlay,
        ),
      ),
    );
    if (video != null && mounted) Navigator.of(context).pop(video);
  }

  Future<void> _openRoutine(VocalCatalog c, VocalRoutine r) async {
    final video = await Navigator.of(context).push<VocalVideoRequest>(
      MaterialPageRoute(
        builder: (_) => VocalRoutinePage(
          routine: r,
          catalog: c,
          history: _history,
          beforePlay: widget.beforePlay,
        ),
      ),
    );
    if (video != null && mounted) Navigator.of(context).pop(video);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(VocalStrings.title)),
    // Not under Android's navigation bar (seen on the A16).
    body: SafeArea(
      top: false,
      child: FutureBuilder<VocalCatalog>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(VocalStrings.loadError),
                  TextButton(
                    onPressed: () => setState(
                      () => _catalog = loadVocalCatalog(bundle: widget.bundle),
                    ),
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            );
          }
          final c = snapshot.data;
          if (c == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final shown = c.exercises.where(_matches).toList();
          return ListView(
            key: const Key('vocalPanelList'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const _Disclaimer(),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: _history,
                builder: (context, _) => Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        key: const Key('vocalStreak'),
                        label: VocalStrings.streak,
                        value: '${_history.streak()}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Stat(
                        key: const Key('vocalWeekMinutes'),
                        label: VocalStrings.weekMinutes,
                        value: '${_history.weekMinutes()}',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                VocalStrings.routines,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                // A fixed height that fits two lines of name at any width
                // (a ratio overflowed on narrow phones).
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  mainAxisExtent:
                      MediaQuery.textScalerOf(context).scale(14) * 6 + 40,
                ),
                children: [
                  for (final r in c.routines)
                    Card(
                      key: Key('vocalRoutine_${r.id}'),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openRoutine(c, r),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _routineIcons[r.icon] ?? '🎵',
                                style: const TextStyle(fontSize: 22),
                              ),
                              Text(
                                r.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(_minutesLabel(r.totalSec)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                VocalStrings.exercises,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('vocalSearch'),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: VocalStrings.search,
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _chip(
                      VocalStrings.allCategories,
                      _category == null,
                      () => setState(() => _category = null),
                      key: const Key('vocalCategory_all'),
                    ),
                    for (final cat in vocalCategories)
                      _chip(
                        VocalStrings.categoryNames[cat]!,
                        _category == cat,
                        () => setState(() => _category = cat),
                        icon: _categoryIcons[cat],
                        key: Key('vocalCategory_$cat'),
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  DropdownButton<String?>(
                    key: const Key('vocalLevel'),
                    value: _level,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text(VocalStrings.allLevels),
                      ),
                      for (final l in vocalLevels)
                        DropdownMenuItem(
                          value: l,
                          child: Text(VocalStrings.levelNames[l]!),
                        ),
                    ],
                    onChanged: (v) => setState(() => _level = v),
                  ),
                  DropdownButton<int?>(
                    key: const Key('vocalDuration'),
                    value: _maxDuration,
                    items: const [
                      DropdownMenuItem(
                        value: null,
                        child: Text(VocalStrings.anyDuration),
                      ),
                      DropdownMenuItem(
                        value: 60,
                        child: Text(VocalStrings.upTo1Min),
                      ),
                      DropdownMenuItem(
                        value: 120,
                        child: Text(VocalStrings.upTo2Min),
                      ),
                    ],
                    onChanged: (v) => setState(() => _maxDuration = v),
                  ),
                ],
              ),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(VocalStrings.noResults),
                ),
              for (final e in shown)
                Card(
                  child: ListTile(
                    key: Key('vocalExercise_${e.id}'),
                    minVerticalPadding: 12,
                    leading: CircleAvatar(
                      backgroundColor:
                          (_categoryColors[e.category] ?? Colors.grey)
                              .withValues(alpha: .2),
                      child: Icon(
                        _categoryIcons[e.category],
                        color: _categoryColors[e.category],
                      ),
                    ),
                    title: Text(e.name),
                    subtitle: Text(
                      '${VocalStrings.categoryNames[e.category]} · '
                      '${VocalStrings.levelNames[e.level]} · '
                      '${_minutesLabel(e.durationSec)}',
                    ),
                    trailing: e.videos.isEmpty
                        ? null
                        : const Icon(Icons.smart_display_outlined),
                    onTap: () => _openExercise(c, e),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    IconData? icon,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ChoiceChip(
      key: key,
      avatar: icon == null ? null : Icon(icon, size: 16),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    ),
  );
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('vocalDisclaimer'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0x33FFB74D),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0x88FFB74D)),
    ),
    child: const Row(
      children: [
        Icon(Icons.health_and_safety_outlined),
        SizedBox(width: 8),
        Expanded(child: Text(VocalStrings.disclaimer)),
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}

/// The reference videos of an exercise: the main "Ir para o vídeo" button
/// (at the second), the video's name and channel, and "Copiar link".
class VocalVideoButtons extends StatelessWidget {
  const VocalVideoButtons({super.key, required this.videos});

  final List<VocalVideo> videos;

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, v) in videos.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          Semantics(
            button: true,
            label: VocalStrings.goToVideoSemantics(spokenVideoTime(v.startSec)),
            excludeSemantics: true,
            child: FilledButton.icon(
              key: Key('vocalGoToVideo_$i'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
              onPressed: () => Navigator.of(context).pop(v),
              icon: const Icon(Icons.play_arrow_rounded, size: 26),
              label: Text(
                VocalStrings.goToVideo(formatVideoTime(v.startSec)),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${v.title} · ${v.channel}',
            style: const TextStyle(fontSize: 12),
          ),
          Text(
            '${VocalStrings.startsAt(formatVideoTime(v.startSec))}'
            '${v.verified ? '' : ' (não verificado)'} · '
            '${VocalStrings.noInternetHint}',
            style: const TextStyle(fontSize: 12),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: Key('vocalCopyLink_$i'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: v.shortUrl));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text(VocalStrings.linkCopied)),
                  );
                }
              },
              icon: const Icon(Icons.link, size: 18),
              label: const Text(VocalStrings.copyLink),
            ),
          ),
        ],
      ],
    );
  }
}

class VocalExerciseDetailPage extends StatefulWidget {
  const VocalExerciseDetailPage({
    super.key,
    required this.exercise,
    required this.catalog,
    required this.history,
    this.beforePlay,
  });

  final VocalExerciseInfo exercise;
  final VocalCatalog catalog;
  final VocalPracticeHistory history;
  final Future<void> Function()? beforePlay;

  @override
  State<VocalExerciseDetailPage> createState() =>
      _VocalExerciseDetailPageState();
}

class _VocalExerciseDetailPageState extends State<VocalExerciseDetailPage> {
  Timer? _timer;
  int _elapsed = 0;
  int _reps = 0;
  DateTime? _startedAt;
  bool _done = false;

  VocalExerciseInfo get e => widget.exercise;

  void _toggleTimer() {
    if (_timer != null) {
      _timer!.cancel();
      setState(() => _timer = null);
      return;
    }
    _startedAt ??= DateTime.now();
    setState(() {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed++);
      });
    });
  }

  Future<void> _markDone() async {
    await widget.history.add(
      VocalPracticeLog(
        kind: 'exercicio',
        refId: e.id,
        startedAt: _startedAt ?? DateTime.now(),
        durationSec: _elapsed > 0 ? _elapsed : e.durationSec,
        completed: true,
      ),
    );
    if (!mounted) return;
    setState(() => _done = true);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(VocalStrings.markedDone)));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _section(String title, List<String> items, {bool numbered = false}) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          for (final (i, item) in items.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                numbered ? '${i + 1}. $item' : '• $item',
                style: const TextStyle(fontSize: 17, height: 1.35),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mm = formatVideoTime(_elapsed);
    return Scaffold(
      appBar: AppBar(title: Text(e.name)),
      body: ListView(
        key: const Key('vocalExerciseDetail'),
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          40 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: [
          Text(
            '${VocalStrings.categoryNames[e.category]} · '
            '${VocalStrings.levelNames[e.level]} · '
            '${_minutesLabel(e.durationSec)} · ${e.repetitions}',
          ),
          const SizedBox(height: 12),
          VocalVideoButtons(videos: e.videos),
          _section(VocalStrings.objective, [e.objective]),
          _section(VocalStrings.steps, e.steps, numbered: true),
          if (e.melodicPattern != null)
            _section(VocalStrings.melodicPattern, [e.melodicPattern!]),
          if (e.guide != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: VocalGuideButton(
                exercise: e.guide!,
                label: VocalStrings.listenMelody,
                beforePlay: widget.beforePlay,
              ),
            ),
          _section(VocalStrings.commonMistakes, e.mistakes),
          _section(VocalStrings.tips, e.tips),
          if (e.stopIf.isNotEmpty)
            Container(
              key: const Key('vocalStopIf'),
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x33EF5350),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x99EF5350)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.warning_amber_rounded),
                      SizedBox(width: 6),
                      Text(
                        VocalStrings.stopIf,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  for (final s in e.stopIf)
                    Text('• $s', style: const TextStyle(fontSize: 16)),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    mm,
                    key: const Key('vocalTimer'),
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                  Text(VocalStrings.reps(_reps)),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('vocalTimerToggle'),
                        onPressed: _toggleTimer,
                        icon: Icon(
                          _timer == null ? Icons.play_arrow : Icons.pause,
                        ),
                        label: Text(
                          _timer == null
                              ? VocalStrings.timerStart
                              : VocalStrings.timerPause,
                        ),
                      ),
                      IconButton(
                        tooltip: VocalStrings.addRep,
                        onPressed: () => setState(() => _reps++),
                        icon: const Icon(Icons.exposure_plus_1),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _elapsed = 0;
                          _reps = 0;
                        }),
                        child: const Text(VocalStrings.timerReset),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('vocalMarkDone'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _done ? null : _markDone,
            icon: Icon(_done ? Icons.check_circle : Icons.check),
            label: const Text(VocalStrings.markDone),
          ),
        ],
      ),
    );
  }
}

class VocalRoutinePage extends StatefulWidget {
  const VocalRoutinePage({
    super.key,
    required this.routine,
    required this.catalog,
    required this.history,
    this.beforePlay,
  });

  final VocalRoutine routine;
  final VocalCatalog catalog;
  final VocalPracticeHistory history;
  final Future<void> Function()? beforePlay;

  @override
  State<VocalRoutinePage> createState() => _VocalRoutinePageState();
}

class _VocalRoutinePageState extends State<VocalRoutinePage> {
  late final VocalRoutineRun _run = VocalRoutineRun(widget.routine)
    ..onStepChanged = (() {
      unawaited(HapticFeedback.mediumImpact());
    })
    ..addListener(_changed);
  Timer? _timer;
  bool _logged = false;

  void _changed() {
    if (_run.finished && !_logged) {
      _logged = true;
      _timer?.cancel();
      _timer = null;
      unawaited(HapticFeedback.heavyImpact());
      unawaited(
        widget.history.add(
          VocalPracticeLog(
            kind: 'rotina',
            refId: widget.routine.id,
            startedAt: _run.startedAt ?? DateTime.now(),
            durationSec: _run.elapsedTotal,
            completed: true,
          ),
        ),
      );
    }
  }

  void _startOrPause() {
    if (_run.running) {
      _run.pause();
      _timer?.cancel();
      _timer = null;
    } else {
      _run.start();
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _run.tick());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.routine.name)),
    body: ListenableBuilder(
      listenable: _run,
      builder: (context, _) {
        final steps = widget.routine.steps;
        final exercise = widget.catalog.exercise(_run.step.exerciseId);
        return ListView(
          key: const Key('vocalRoutine'),
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            40 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          children: [
            LinearProgressIndicator(
              key: const Key('vocalRoutineProgress'),
              value: _run.progress,
              minHeight: 8,
            ),
            const SizedBox(height: 12),
            if (_run.finished)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  VocalStrings.routineDone,
                  key: Key('vocalRoutineDone'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
              )
            else ...[
              Text(VocalStrings.stepOf(_run.index + 1, steps.length)),
              Text(
                exercise?.name ?? _run.step.exerciseId,
                key: const Key('vocalRoutineStepName'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                formatVideoTime(_run.remainingInStep),
                key: const Key('vocalRoutineRemaining'),
                style: Theme.of(context).textTheme.displaySmall,
              ),
              Wrap(
                spacing: 8,
                children: [
                  IconButton.outlined(
                    key: const Key('vocalRoutinePrevious'),
                    tooltip: VocalStrings.routinePrevious,
                    onPressed: _run.previous,
                    icon: const Icon(Icons.skip_previous),
                  ),
                  FilledButton.icon(
                    key: const Key('vocalRoutinePlay'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _startOrPause,
                    icon: Icon(_run.running ? Icons.pause : Icons.play_arrow),
                    label: Text(
                      _run.running
                          ? VocalStrings.routinePause
                          : (_run.elapsedTotal == 0
                                ? VocalStrings.routineStart
                                : VocalStrings.routineResume),
                    ),
                  ),
                  IconButton.outlined(
                    key: const Key('vocalRoutineNext'),
                    tooltip: VocalStrings.routineNext,
                    onPressed: _run.next,
                    icon: const Icon(Icons.skip_next),
                  ),
                ],
              ),
              if (exercise != null) ...[
                const SizedBox(height: 12),
                VocalVideoButtons(videos: exercise.videos),
                const SizedBox(height: 8),
                for (final (i, s) in exercise.steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${i + 1}. $s',
                      style: const TextStyle(fontSize: 18, height: 1.35),
                    ),
                  ),
              ],
            ],
            const Divider(height: 32),
            for (final (i, s) in steps.indexed)
              ListTile(
                dense: true,
                leading: Icon(
                  i < _run.index || _run.finished
                      ? Icons.check_circle
                      : i == _run.index
                      ? Icons.play_circle
                      : Icons.circle_outlined,
                ),
                title: Text(
                  widget.catalog.exercise(s.exerciseId)?.name ?? s.exerciseId,
                ),
                trailing: Text(_minutesLabel(s.durationSec)),
              ),
          ],
        );
      },
    ),
  );
}
