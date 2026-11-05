import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../storage/account_session.dart';
import '../storage/json_store.dart';
import 'send_errors.dart';
import 'sent_notices.dart';
import 'sync_job.dart';

/// Fila genérica de pedidos feitos sem sinal, no mesmo modelo da `VisitQueue`:
/// persistida em [JsonStore], reenviada sozinha quando o sinal volta (a cada 30
/// segundos enquanto houver pendência, ao voltar ao app e ao puxar a tela) e
/// com a chave de idempotência gerada uma vez, quando o pedido entra.
///
/// Tentativa: qualquer 2xx (201 criou, 200 reenvio) tira o pedido da fila; erro
/// de rede, 401, 408, 429 e 5xx continuam tentando; 409, 422 e demais 4xx
/// param o envio com o motivo escrito, para a pessoa tentar de novo ou
/// descartar. Nada sai da fila sem ter subido ou sem a pessoa descartar.
class SyncQueue extends ChangeNotifier implements AccountBound {
  SyncQueue({required this._dio, JsonStore? store, this.onSent})
    : _store = store ?? JsonStore();

  final Dio _dio;
  final JsonStore _store;

  /// Chamado quando ao menos um pedido subiu (para atualizar a agenda).
  final Future<void> Function()? onSent;

  static const _file = 'fila_envios';

  final List<SyncJob> _items = [];
  bool _syncing = false;
  bool _offline = false;
  Timer? _timer;

  List<SyncJob> get items => List.unmodifiable(_items);
  bool get syncing => _syncing;
  bool get offline => _offline;
  bool get isEmpty => _items.isEmpty;

  List<SyncJob> ofKind(String kind) =>
      _items.where((j) => j.kind == kind).toList();

  /// Pedido ainda na fila para este registro (ex.: finalização da visita 12).
  SyncJob? pendingFor(String kind, int targetId) => _items
      .where((j) => j.kind == kind && j.targetId == targetId)
      .firstOrNull;

  /// Muda quando a conta sai: envio em andamento da conta anterior para ali.
  int _session = 0;

  Future<void> start() async {
    final session = _session;
    final json = await _store.read(_file);
    if (session != _session) return;
    _items
      ..clear()
      ..addAll(
        (json as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SyncJob.fromJson),
      );
    notifyListeners();
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_items.isNotEmpty) sync();
    });
    await sync();
  }

  /// Guarda o pedido no aparelho. Não envia: quem chama acabou de falhar por
  /// falta de sinal; o reenvio fica com o Timer, com a volta ao app e com
  /// [sync]. Pedido igual (mesmo tipo e registro) não entra duas vezes.
  Future<SyncJob> enqueue({
    required String kind,
    required String method,
    required String path,
    required String title,
    String? subtitle,
    Map<String, dynamic>? body,
    String? clientRequestId,
    int? targetId,
  }) async {
    if (targetId != null) {
      final existing = pendingFor(kind, targetId);
      if (existing != null) return existing;
    }
    final job = SyncJob(
      localId: SyncJob.newLocalId(),
      kind: kind,
      method: method,
      path: path,
      title: title,
      subtitle: subtitle,
      body: body,
      clientRequestId: clientRequestId,
      targetId: targetId,
      createdAt: DateTime.now(),
    );
    _items.add(job);
    await _persist();
    notifyListeners();
    return job;
  }

  /// Envios feitos sem a pessoa esperar, para o aviso "Enviado ao servidor".
  final notices = SentNotices();

  Future<void> sync() async {
    if (_syncing || _items.isEmpty) return;
    final session = _session;
    _syncing = true;
    notifyListeners();

    var sentAny = false;
    try {
      for (final job in List.of(_items)) {
        if (session != _session) return;
        if (job.blocked) continue;
        try {
          await _dio.request<dynamic>(
            job.path,
            data: job.requestBody,
            options: Options(method: job.method),
          );
          if (session != _session) return;
          _items.remove(job);
          await _persist();
          notices.record(job.localId, job.subtitle ?? job.title);
          sentAny = true;
          _offline = false;
        } on DioException catch (e) {
          if (session != _session) return;
          if (isNetworkError(e)) {
            _offline = true;
            break; // sem sinal: tenta tudo de novo mais tarde
          }
          final status = e.response?.statusCode;
          if (status == 409) {
            job
              ..keyConflict = true
              ..blocked = true
              ..lastError =
                  'Este envio entrou em conflito com outro já registrado. '
                  'Tente de novo para enviar como um novo registro, ou descarte.';
          } else {
            job.lastError = serverMessage(e);
            if (isPermanentRejection(status)) job.blocked = true;
          }
          await _persist();
        }
        notifyListeners();
      }
    } finally {
      if (session == _session) {
        _syncing = false;
        notifyListeners();
      }
    }

    notices.flush();
    if (sentAny) await onSent?.call();
  }

  /// Tenta de novo um pedido parado. Depois de 409 a chave é trocada.
  Future<void> retry(String localId) async {
    for (final j in _items.where((j) => j.localId == localId)) {
      j
        ..lastError = null
        ..blocked = false;
      if (j.keyConflict) {
        if (j.clientRequestId != null) {
          j.clientRequestId = SyncJob.newClientRequestId();
        }
        j.keyConflict = false;
      }
    }
    await _persist();
    notifyListeners();
    await sync();
  }

  Future<void> discard(String localId) async {
    _items.removeWhere((j) => j.localId == localId);
    await _persist();
    notifyListeners();
  }

  @override
  void closeAccount() {
    _session++;
    _timer?.cancel();
    _timer = null;
    _syncing = false;
    _offline = false;
    _items.clear();
    notifyListeners();
  }

  /// Ao sair da conta.
  Future<void> clear() async {
    _items.clear();
    await _store.delete(_file);
    notifyListeners();
  }

  Future<void> _persist() =>
      _store.write(_file, _items.map((j) => j.toJson()).toList());

  @override
  void dispose() {
    notices.dispose();
    _timer?.cancel();
    super.dispose();
  }
}
