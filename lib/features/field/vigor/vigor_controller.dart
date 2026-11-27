import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../cycles/cycle_models.dart';
import 'vigor_models.dart';
import 'vigor_repository.dart';
import 'vigor_season.dart';

enum VigorState {
  loading,
  reading,
  gaveUp,
  ready,
  noImages,
  disabled,
  noLocation,
  unavailable,
  offline,
  failed,
}

/// Estado da aba "Vigor" de um talhão. Pede a safra escolhida e, à parte, a
/// anterior (a linha de comparação). Na primeira vez o servidor devolve a série aos
/// poucos: enquanto vier parcial, pergunta de novo a cada [pollInterval], no máximo
/// [maxPolls] vezes, e depois desiste (o web faz 8 vezes a cada 6 s). A safra
/// anterior que falha não derruba a atual: a aba segue sem comparação.
class VigorController extends ChangeNotifier {
  VigorController(
    this._repo, {
    required this.fieldId,
    required this.cycles,
    DateTime? today,
    this.pollInterval = const Duration(seconds: 6),
    this.maxPolls = 8,
  }) : _today = today ?? DateTime.now();

  final VigorRepository _repo;
  final int fieldId;
  final List<Cycle> cycles;
  final DateTime _today;
  final Duration pollInterval;
  final int maxPolls;

  VigorSeries? _series;
  Object? _error;
  bool _loading = true;
  int _token = 0;
  int _polls = 0;
  Timer? _timer;
  bool _disposed = false;

  VigorSeries? get series => _series;

  Cycle? get _season => chooseSeason(cycles);

  /// O servidor ainda lê parte das imagens e a conta de tentativas acabou.
  bool get gaveUp => (_series?.current?.partial ?? false) && _polls >= maxPolls;

  VigorState get state {
    final s = _series;
    if (s == null) {
      if (_loading) return VigorState.loading;
      return _error != null && isNetworkError(_error!)
          ? VigorState.offline
          : VigorState.failed;
    }
    switch (s.availability) {
      case VigorAvailability.disabled:
        return VigorState.disabled;
      case VigorAvailability.noLocation:
        return VigorState.noLocation;
      case VigorAvailability.unavailable:
        return VigorState.unavailable;
      case VigorAvailability.available:
        break;
    }
    final current = s.current;
    if (current == null) return VigorState.unavailable;
    if (current.observations.isEmpty) {
      if (current.partial) {
        return gaveUp ? VigorState.gaveUp : VigorState.reading;
      }
      return VigorState.noImages;
    }
    return VigorState.ready;
  }

  Future<void> load() async {
    final token = ++_token;
    _timer?.cancel();
    _polls = 0;
    _loading = true;
    _error = null;
    notifyListeners();
    final season = _season;
    final earlier = season == null ? null : previousSeason(cycles, season);
    try {
      final results = await Future.wait([
        _repo.series(
          fieldId,
          period: season == null ? null : seasonPeriod(season, today: _today),
        ),
        if (earlier != null) _previous(earlier),
      ]);
      if (token != _token) return;
      _series = _compose(results[0]!, earlier == null ? null : results[1]);
    } on Object catch (e) {
      if (token != _token) return;
      _series = null;
      _error = e;
    }
    _loading = false;
    _notify();
    _schedulePoll(token);
  }

  /// "Tentar de novo": zera a conta e pergunta tudo outra vez.
  Future<void> retry() => load();

  Future<VigorSeries?> _previous(Cycle earlier) async {
    try {
      return await _repo.series(
        fieldId,
        period: seasonPeriod(earlier, today: _today),
      );
    } on Object {
      return null;
    }
  }

  VigorSeries _compose(VigorSeries base, VigorSeries? earlierSeries) {
    final season = _season;
    final earlier = season == null ? null : previousSeason(cycles, season);
    return VigorSeries(
      availability: base.availability,
      reason: base.reason,
      source: base.source,
      readingArea: base.readingArea,
      current: season == null
          ? base.current
          : base.current?.copyWith(label: season.name),
      previous: earlier != null && earlierSeries?.current != null
          ? earlierSeries!.current!.copyWith(label: earlier.name)
          : (season == null ? base.previous : null),
    );
  }

  void _schedulePoll(int token) {
    final current = _series?.current;
    if (current == null || !current.partial || _polls >= maxPolls) return;
    _timer = Timer(pollInterval, () => _poll(token));
  }

  Future<void> _poll(int token) async {
    if (token != _token || _disposed) return;
    _polls++;
    final season = _season;
    try {
      final fresh = await _repo.series(
        fieldId,
        period: season == null ? null : seasonPeriod(season, today: _today),
      );
      if (token != _token) return;
      _series = _compose(fresh, null).copyWith(
        previous: _series?.previous,
        clearPrevious: _series?.previous == null,
      );
      _notify();
      _schedulePoll(token);
    } on Object {
      // Pergunta repetida que falha: fica o que já está na tela.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
