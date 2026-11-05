import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/storage/account_session.dart';
import 'agenda_repository.dart';
import 'models.dart';

enum SyncState { idle, syncing, offline, error }

/// Estado da agenda: mostra primeiro o que está guardado no aparelho e
/// depois atualiza pela API, quando houver sinal.
class AgendaController extends ChangeNotifier implements AccountBound {
  AgendaController(this._repository);

  final AgendaRepository _repository;

  AgendaSnapshot? _snapshot;
  SyncState _sync = SyncState.idle;

  AgendaSnapshot? get snapshot => _snapshot;
  SyncState get sync => _sync;
  bool get hasData => _snapshot != null;

  /// Muda quando a conta sai: resposta atrasada da conta anterior é ignorada.
  int _session = 0;

  StreamSubscription<void>? _changes;

  Future<void> start() async {
    final session = _session;
    final local = await _repository.loadLocal();
    if (session != _session) return;
    _snapshot = local;
    notifyListeners();
    await _changes?.cancel();
    _changes = _repository.changes.listen((_) => _reload(session));
    await refresh();
  }

  /// Relê o banco quando algo muda, por edição ou por dado que desceu. Rajadas viram
  /// uma leitura só.
  void _reload(int session) {
    if (_reloading) {
      _reloadAgain = true;
      return;
    }
    _reloading = true;
    _repository.loadLocal().then((snapshot) {
      if (session == _session && snapshot != null) {
        _snapshot = snapshot;
        notifyListeners();
      }
    }).whenComplete(() {
      _reloading = false;
      if (_reloadAgain) {
        _reloadAgain = false;
        _reload(session);
      }
    });
  }

  bool _reloading = false;
  bool _reloadAgain = false;

  Future<void> refresh() async {
    final session = _session;
    _sync = SyncState.syncing;
    notifyListeners();
    try {
      final snapshot = await _repository.sync(isCurrent: () => session == _session);
      if (session != _session) return;
      _snapshot = snapshot;
      _sync = SyncState.idle;
    } catch (e) {
      if (session != _session) return;
      debugPrint('Falha ao atualizar a agenda: $e');
      _sync = isNetworkError(e) ? SyncState.offline : SyncState.error;
    }
    notifyListeners();
  }

  @override
  void closeAccount() {
    _session++;
    _changes?.cancel();
    _changes = null;
    _snapshot = null;
    _sync = SyncState.idle;
    notifyListeners();
  }

  /// Apaga os dados do aparelho (ao sair da conta).
  Future<void> clear() async {
    await _repository.clearLocal();
    _snapshot = null;
    _sync = SyncState.idle;
    notifyListeners();
  }

  Field? field(int id) => _snapshot?.fields.where((f) => f.id == id).firstOrNull;
  Farm? farm(int id) => _snapshot?.farms.where((f) => f.id == id).firstOrNull;

  List<Operation> _pendingWhere(bool Function(DateTime day) test) {
    final ops = _snapshot?.operations ?? const <Operation>[];
    return ops.where((o) => o.pending && test(dateOnly(o.date))).toList()
      ..sort(_byDateTime);
  }

  DateTime get _today => dateOnly(DateTime.now());

  List<Operation> get overdue => _pendingWhere((d) => d.isBefore(_today));
  List<Operation> get today => _pendingWhere((d) => d == _today);
  List<Operation> get upcoming => _pendingWhere(
        (d) => d.isAfter(_today) && d.isBefore(_today.add(const Duration(days: 8))),
      );

  List<Visit> get openVisits =>
      (_snapshot?.visits ?? const <Visit>[]).where((v) => v.open).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  List<Operation> operationsOf(int fieldId) =>
      (_snapshot?.operations ?? const <Operation>[])
          .where((o) => o.fieldId == fieldId)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  List<Visit> visitsOf(int fieldId) =>
      (_snapshot?.visits ?? const <Visit>[])
          .where((v) => v.fieldId == fieldId)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  static int _byDateTime(Operation a, Operation b) {
    final byDate = a.date.compareTo(b.date);
    return byDate != 0 ? byDate : (a.time ?? '').compareTo(b.time ?? '');
  }
}
