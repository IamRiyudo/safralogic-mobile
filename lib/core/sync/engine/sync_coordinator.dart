import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../db/app_database.dart';
import '../../storage/account_session.dart';
import 'changes_puller.dart';
import 'sync_engine.dart';

/// Peças do motor para a conta aberta.
class SyncParts {
  const SyncParts({required this.db, required this.engine, required this.puller});

  final AppDatabase db;
  final SyncEngine engine;
  final ChangesPuller puller;
}

enum SyncActivity { idle, syncing, offline, error }

/// Quando sincronizar: ao abrir, depois de gravar, ao voltar ao app e a cada 30
/// segundos enquanto houver pendência. Sobe antes de baixar, para o servidor já
/// devolver o que acabou de receber.
class SyncCoordinator extends ChangeNotifier implements AccountBound {
  SyncCoordinator(this._parts, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Future<SyncParts> Function() _parts;
  final DateTime Function() _clock;
  DateTime? _lastUploadAt;

  SyncActivity _activity = SyncActivity.idle;
  int _pending = 0;
  int _attention = 0;
  bool _running = false;
  bool _again = false;
  int _session = 0;
  Timer? _timer;

  SyncActivity get activity => _activity;

  /// Pedidos à espera de envio.
  int get pending => _pending;

  /// Quando a última rodada subiu tudo o que dava, sem falta de sinal nem erro do
  /// servidor. Vale desde que o app abriu.
  DateTime? get lastUploadAt => _lastUploadAt;

  /// Pedidos parados, que esperam uma decisão da pessoa.
  int get attention => _attention;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_pending > 0) sync();
    });
    unawaited(sync());
  }

  /// Pedido feito no meio de uma rodada roda de novo ao final, para a gravação
  /// nova não ficar esperando o relógio.
  Future<void> sync() async {
    if (_running) {
      _again = true;
      return;
    }
    final session = _session;
    _running = true;
    _set(SyncActivity.syncing);
    try {
      do {
        _again = false;
        final parts = await _parts();
        if (session != _session) return;
        final uploaded = await parts.engine.upload();
        if (session != _session) return;
        await _refreshCounts(parts.db);
        if (uploaded == UploadOutcome.finished) _lastUploadAt = _clock();
        if (uploaded == UploadOutcome.offline) {
          _set(SyncActivity.offline);
          return;
        }
        // Falha do servidor no envio não impede a descida: o pedido preso para com erro
        // visível depois de algumas rodadas, e o que há de novo no servidor chega.
        final pulled = await parts.puller.pullAll();
        if (session != _session) return;
        if (pulled == PullOutcome.offline) {
          _set(SyncActivity.offline);
          return;
        }
        _set(uploaded == UploadOutcome.serverUnavailable ? SyncActivity.error : SyncActivity.idle);
      } while (_again);
    } catch (e) {
      if (session != _session) return;
      debugPrint('Falha na sincronização: ${e.runtimeType}');
      _set(SyncActivity.error);
    } finally {
      if (session == _session) _running = false;
    }
  }

  /// Baixa só [entityPath], sem subir a fila: a tela que acompanha uma mudança no
  /// servidor chama a cada poucos segundos. Uma rodada em curso já baixa tudo, então
  /// esta não roda junto; e o pedido de rodada que chegar no meio roda ao final.
  Future<void> refresh(String entityPath) async {
    if (_running) return;
    final session = _session;
    _running = true;
    try {
      final parts = await _parts();
      if (session != _session) return;
      await parts.puller.pullOne(entityPath);
    } catch (e) {
      debugPrint('Falha ao acompanhar $entityPath: ${e.runtimeType}');
    } finally {
      if (session == _session) {
        _running = false;
        if (_again) unawaited(sync());
      }
    }
  }

  Future<void> _refreshCounts(AppDatabase db) async {
    final rows = await db.select(db.outboxEntries).get();
    _attention = rows.where((e) => e.state != OutboxStates.pending).length;
    _pending = rows.length - _attention;
  }

  void _set(SyncActivity activity) {
    _activity = activity;
    notifyListeners();
  }

  @override
  void closeAccount() {
    _session++;
    _timer?.cancel();
    _timer = null;
    _running = false;
    _again = false;
    _pending = 0;
    _attention = 0;
    _lastUploadAt = null;
    _activity = SyncActivity.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
