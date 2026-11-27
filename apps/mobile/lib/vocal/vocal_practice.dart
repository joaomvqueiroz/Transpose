import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vocal_catalog.dart';

/// One finished practice (an exercise or a whole routine), kept on the phone.
@immutable
class VocalPracticeLog {
  const VocalPracticeLog({
    required this.kind,
    required this.refId,
    required this.startedAt,
    required this.durationSec,
    required this.completed,
  });

  factory VocalPracticeLog.fromJson(Map<String, Object?> j) => VocalPracticeLog(
    kind: j['tipo'] as String? ?? 'exercicio',
    refId: j['ref_id'] as String? ?? '',
    startedAt:
        DateTime.tryParse(j['iniciado_em'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    durationSec: (j['duracao_seg'] as num?)?.toInt() ?? 0,
    completed: j['concluido'] == true,
  );

  /// "exercicio" or "rotina".
  final String kind;
  final String refId;
  final DateTime startedAt;
  final int durationSec;
  final bool completed;

  Map<String, Object?> toJson() => {
    'tipo': kind,
    'ref_id': refId,
    'iniciado_em': startedAt.toIso8601String(),
    'duracao_seg': durationSec,
    'concluido': completed,
  };
}

/// The practice history (shared_preferences, as the rest of the app's
/// small settings). Only the latest 500 entries are kept.
class VocalPracticeHistory extends ChangeNotifier {
  static const _key = 'transpono.vocal.history.v1';
  static const _limit = 500;

  List<VocalPracticeLog> _logs = const [];
  bool _read = false;
  List<VocalPracticeLog> get logs => _logs;

  Future<void> load() async {
    if (_read) return;
    _read = true;
    try {
      final raw = await SharedPreferencesAsync().getString(_key);
      if (raw != null) {
        _logs = [
          for (final e in jsonDecode(raw) as List)
            VocalPracticeLog.fromJson((e as Map).cast<String, Object?>()),
        ];
        notifyListeners();
      }
    } on Object {
      // A damaged or missing record starts a new history.
    }
  }

  Future<void> add(VocalPracticeLog log) async {
    _logs = [..._logs, log];
    if (_logs.length > _limit) _logs = _logs.sublist(_logs.length - _limit);
    notifyListeners();
    try {
      await SharedPreferencesAsync().setString(
        _key,
        jsonEncode([for (final l in _logs) l.toJson()]),
      );
    } on Object {
      // Kept for this session only.
    }
  }

  /// Days in a row (ending today or yesterday) with a finished practice.
  int streak({DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final days = {
      for (final l in _logs)
        if (l.completed) _day(l.startedAt),
    };
    var day = days.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  /// Minutes practised from Monday of this week.
  int weekMinutes({DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final seconds = _logs
        .where((l) => !_day(l.startedAt).isBefore(monday))
        .fold<int>(0, (sum, l) => sum + l.durationSec);
    return (seconds / 60).round();
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
}

/// A routine played step by step: start, pause, next, previous, finish.
/// Time is pushed in with [tick] (a one-second timer in the screen, or the
/// tests), so the logic does not depend on a clock.
class VocalRoutineRun extends ChangeNotifier {
  VocalRoutineRun(this.routine);

  final VocalRoutine routine;
  int _index = 0;
  int _elapsedInStep = 0;
  int _elapsedTotal = 0;
  bool _running = false;
  bool _finished = false;
  DateTime? _startedAt;

  /// Called when a step changes by itself (time up), to beep or vibrate.
  VoidCallback? onStepChanged;

  int get index => _index;
  bool get running => _running;
  bool get finished => _finished;
  DateTime? get startedAt => _startedAt;
  int get elapsedTotal => _elapsedTotal;
  VocalRoutineStep get step => routine.steps[_index];
  int get remainingInStep =>
      (step.durationSec - _elapsedInStep).clamp(0, step.durationSec);

  /// 0–1 over the whole routine.
  double get progress {
    if (_finished) return 1;
    final before = routine.steps
        .take(_index)
        .fold<int>(0, (s, x) => s + x.durationSec);
    final total = routine.totalSec <= 0 ? 1 : routine.totalSec;
    return ((before + _elapsedInStep) / total).clamp(0.0, 1.0);
  }

  void start() {
    if (_finished) return;
    _startedAt ??= DateTime.now();
    _running = true;
    notifyListeners();
  }

  void pause() {
    _running = false;
    notifyListeners();
  }

  void next() {
    if (_index >= routine.steps.length - 1) {
      _finish();
      return;
    }
    _index++;
    _elapsedInStep = 0;
    notifyListeners();
  }

  void previous() {
    if (_index == 0) {
      _elapsedInStep = 0;
    } else {
      _index--;
      _elapsedInStep = 0;
    }
    _finished = false;
    notifyListeners();
  }

  void tick([int seconds = 1]) {
    if (!_running || _finished) return;
    _elapsedInStep += seconds;
    _elapsedTotal += seconds;
    if (_elapsedInStep >= step.durationSec) {
      if (_index >= routine.steps.length - 1) {
        _finish();
        return;
      }
      _index++;
      _elapsedInStep = 0;
      onStepChanged?.call();
    }
    notifyListeners();
  }

  void _finish() {
    _finished = true;
    _running = false;
    notifyListeners();
  }
}
