import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/storage/json_store.dart';
import 'assistant_models.dart';
import 'assistant_service.dart';
import 'sse_parser.dart';
import 'tool_info.dart';

/// Quantas mensagens ficam guardadas no aparelho (`LIMITE_MENSAGENS` do web).
const assistantHistoryLimit = 60;

/// Intervalo entre repintar a resposta que chega: junta os pedaços em lote em
/// vez de redesenhar a cada token.
const assistantFlushInterval = Duration(milliseconds: 60);

/// Conversa com o assistente: mensagens, resposta em andamento e histórico
/// local por usuário. Não abre link nem executa nada do que o modelo escreve.
class AssistantController extends ChangeNotifier {
  AssistantController({
    required this._service,
    required this.userId,
    this._store,
  });

  final AssistantService _service;
  final JsonStore? _store;
  final String userId;

  List<ChatMessage> _messages = const [];
  bool _sending = false;
  bool _disposed = false;
  int _counter = 0;
  CancelToken? _token;
  Timer? _flushTimer;
  final StringBuffer _pending = StringBuffer();
  String? _lastText;
  Attachment? _lastAttachment;
  AssistantFailure? _failure;

  List<ChatMessage> get messages => _messages;
  bool get sending => _sending;

  /// Motivo da última falha; `null` se a última pergunta deu certo.
  AssistantFailure? get failure => _failure;

  String get _storeKey => 'assistant_$userId';

  /// Lê o histórico guardado. Arquivo ruim ou ausente vira conversa vazia.
  Future<void> load() async {
    final store = _store;
    if (store == null) return;
    try {
      final raw = await store.read(_storeKey);
      if (raw is List && !_disposed) {
        _messages = [for (final item in raw) ?ChatMessage.fromJson(item)];
        notifyListeners();
      }
    } on Object {
      // Sem histórico guardado a conversa só começa vazia.
    }
  }

  Future<void> _save() async {
    final store = _store;
    if (store == null) return;
    final tail = _messages.length > assistantHistoryLimit
        ? _messages.sublist(_messages.length - assistantHistoryLimit)
        : _messages;
    try {
      await store.write(_storeKey, [for (final m in tail) m.toJson()]);
    } on Object {
      // Disco cheio ou indisponível: a conversa segue só na memória.
    }
  }

  String _nextId() =>
      'msg-${++_counter}-${DateTime.now().microsecondsSinceEpoch}';

  /// Envia a pergunta e acompanha a resposta até o fim do stream.
  Future<void> send(String text, {Attachment? attachment}) async {
    final clean = text.trim();
    if (_sending || (clean.isEmpty && attachment == null)) return;
    _lastText = clean;
    _lastAttachment = attachment;
    _failure = null;

    final answerId = _nextId();
    _messages = [
      ..._messages,
      ChatMessage(
        id: _nextId(),
        role: ChatRole.user,
        text: clean,
        attachmentName: attachment?.name,
      ),
      ChatMessage(id: answerId, role: ChatRole.assistant),
    ];
    _sending = true;
    notifyListeners();

    final token = _token = CancelToken();
    try {
      await for (final event in _service.ask(
        clean,
        attachment: attachment,
        cancelToken: token,
      )) {
        if (_disposed) return;
        if (token.isCancelled) break;
        switch (event) {
          case TextDelta(:final text):
            _pending.write(text);
            _flushTimer ??= Timer(
              assistantFlushInterval,
              () => _flush(answerId),
            );
          case ToolEvent():
            // A ferramenta muda a ordem visual: o texto que veio antes entra primeiro.
            _flush(answerId);
            _update(
              answerId,
              (m) => m.copyWith(tools: applyToolEvent(m.tools, event)),
            );
        }
      }
      _flush(answerId);
      if (token.isCancelled) {
        _update(answerId, (m) => m.copyWith(interrupted: true));
      }
    } on AssistantException catch (e) {
      _flush(answerId);
      _failure = e.failure;
      _update(answerId, (m) => m.copyWith(error: e.message));
    } on DioException catch (e) {
      _flush(answerId);
      if (CancelToken.isCancel(e)) {
        _update(answerId, (m) => m.copyWith(interrupted: true));
      } else {
        _failure = AssistantFailure.server;
        _update(
          answerId,
          (m) => m.copyWith(error: 'Não foi possível falar com o assistente.'),
        );
      }
    } finally {
      _flushTimer?.cancel();
      _flushTimer = null;
      _token = null;
      _sending = false;
      if (!_disposed) {
        notifyListeners();
        unawaited(_save());
      }
    }
  }

  /// Para a resposta em andamento; o que já chegou fica na tela.
  void cancel() => _token?.cancel('parado pela pessoa');

  /// Repete a última pergunta que falhou, tirando o par que não deu certo.
  Future<void> retry() async {
    final text = _lastText;
    if (_sending || text == null || _failure == null || _messages.length < 2) {
      return;
    }
    _messages = _messages.sublist(0, _messages.length - 2);
    await send(text, attachment: _lastAttachment);
  }

  /// Apaga a conversa daqui e do aparelho.
  Future<void> clear() async {
    if (_sending) return;
    _messages = const [];
    _failure = null;
    notifyListeners();
    try {
      await _store?.delete(_storeKey);
    } on Object {
      // Nada a fazer: o arquivo some na próxima gravação.
    }
  }

  void _flush(String answerId) {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_pending.isEmpty) return;
    final chunk = _pending.toString();
    _pending.clear();
    _update(answerId, (m) => m.copyWith(text: m.text + chunk));
  }

  void _update(String id, ChatMessage Function(ChatMessage) change) {
    if (_disposed) return;
    _messages = [for (final m in _messages) m.id == id ? change(m) : m];
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    _token?.cancel('tela fechada');
    super.dispose();
  }
}
