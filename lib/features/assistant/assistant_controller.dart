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
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final AssistantService _service;
  final JsonStore? _store;
  final String userId;
  final DateTime Function() _now;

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
        _messages = [
          for (final item in raw) ?ChatMessage.fromJson(item, now: _now()),
        ];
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
    final typed = text.trim();
    final clean = attachment == null
        ? (_choiceByNumber(typed) ?? typed)
        : typed;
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
          case PendingActionEvent(:final action):
            _flush(answerId);
            _propose(answerId, action);
          case ChoicesEvent(:final items):
            _flush(answerId);
            _update(answerId, (m) => m.copyWith(choices: items));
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

  /// O servidor guarda uma proposta por pessoa: a nova troca a anterior. O
  /// cartão antigo que ainda espera vira "substituída" e o Desfazer aberto cai,
  /// senão os dois botões levariam a um 404 sem a pessoa entender por quê.
  void _propose(String answerId, PendingAction action) {
    _messages = [
      for (final m in _messages)
        if (m.id == answerId)
          m.copyWith(action: ActionCard(action: action))
        else if (m.action?.state == PendingActionState.waiting)
          m.copyWith(
            action: m.action!.copyWith(state: PendingActionState.superseded),
          )
        else if (m.action?.undoId != null)
          m.copyWith(action: m.action!.copyWith(undoId: null))
        else
          m,
    ];
    notifyListeners();
  }

  ActionCard? _card(String messageId) =>
      _messages.where((m) => m.id == messageId).firstOrNull?.action;

  void _setCard(String messageId, ActionCard Function(ActionCard) change) {
    if (_disposed) return;
    _update(messageId, (m) => m.copyWith(action: change(m.action!)));
    unawaited(_save());
  }

  /// Confirma, descarta ou desfaz a ação do cartão da mensagem [messageId].
  /// O cartão trava enquanto envia: um segundo toque não confirma duas vezes.
  Future<void> decide(
    String messageId,
    ActionDecision decision, {
    String? document,
  }) async {
    final card = _card(messageId);
    if (card == null) return;
    final undoing = decision == ActionDecision.undo;
    if (undoing ? card.state != PendingActionState.saved : !_canDecide(card)) {
      return;
    }
    final id = undoing ? card.undoId : card.action.id;
    if (id == null) return;
    if (!undoing && !card.action.expiresAt.isAfter(_now())) {
      expireAction(messageId);
      return;
    }
    _setCard(
      messageId,
      (c) => c.copyWith(
        state: PendingActionState.sending,
        deciding: decision,
        message: null,
      ),
    );
    try {
      final outcome = await _service.decide(id, decision, document: document);
      _setCard(messageId, (c) => _settle(c, decision, outcome));
    } on AssistantException catch (e) {
      // Sem sinal a proposta pode seguir valendo: volta ao estado de antes,
      // com o motivo à vista e o botão para tentar de novo.
      _setCard(
        messageId,
        (c) => c.copyWith(
          state: undoing
              ? PendingActionState.saved
              : PendingActionState.waiting,
          deciding: null,
          message: e.message,
        ),
      );
    }
  }

  bool _canDecide(ActionCard card) => card.state == PendingActionState.waiting;

  ActionCard _settle(
    ActionCard card,
    ActionDecision decision,
    ActionOutcome outcome,
  ) {
    // Desfazer recusado ou vencido: o registro já está gravado, então o cartão
    // segue "salvo", com o motivo, sem novo Desfazer (tentar de novo não ia adiantar).
    if (decision == ActionDecision.undo &&
        (outcome.status == ActionStatus.failed ||
            outcome.status == ActionStatus.expired)) {
      return card.copyWith(
        state: PendingActionState.saved,
        deciding: null,
        message: outcome.message,
        undoId: null,
      );
    }
    final state = switch (outcome.status) {
      ActionStatus.saved => PendingActionState.saved,
      ActionStatus.cancelled => PendingActionState.cancelled,
      ActionStatus.undone => PendingActionState.undone,
      ActionStatus.failed => PendingActionState.failed,
      ActionStatus.expired => PendingActionState.expired,
    };
    return card.copyWith(
      state: state,
      deciding: null,
      message: outcome.message,
      undoId: state == PendingActionState.saved ? outcome.undoId : null,
      link: state == PendingActionState.saved ? outcome.link : null,
    );
  }

  /// O prazo passou: o cartão que ainda espera vira "venceu", sem esperar o 404.
  void expireAction(String messageId) {
    final card = _card(messageId);
    if (card == null || card.state != PendingActionState.waiting) return;
    _setCard(
      messageId,
      (c) => c.copyWith(
        state: PendingActionState.expired,
        message: actionExpiredMessage,
      ),
    );
  }

  /// A caixa de opções diz "Ou responda com o número": só o número ("2" ou
  /// "2.") de uma opção da caixa ainda aberta vale o toque nela e vira o pedido
  /// inteiro da opção. Fora disso, nada muda e o texto vai como foi digitado.
  String? _choiceByNumber(String typed) {
    final match = RegExp(r'^(\d{1,2})\.?$').firstMatch(typed);
    if (match == null || _messages.isEmpty) return null;
    final last = _messages.last;
    if (last.role != ChatRole.assistant || last.choices.isEmpty) return null;
    final number = int.parse(match.group(1)!);
    if (number < 1 || number > last.choices.length) return null;
    return last.choices[number - 1].value;
  }

  /// Em que pé está a pergunta de escolha da mensagem [index]: aberta se é a
  /// última, enviando enquanto a resposta chega, "failed" se a seguinte deu erro
  /// antes de trazer conteúdo, e encerrada quando a conversa seguiu.
  ChoicesState choicesStateAt(int index) {
    final after = _messages.skip(index + 1).toList();
    if (after.isEmpty) return ChoicesState.open;
    final answers = after.where((m) => m.role == ChatRole.assistant);
    bool empty(ChatMessage m) =>
        m.text.isEmpty && m.tools.isEmpty && m.action == null;
    if (answers.any((m) => m.choices.isNotEmpty || !empty(m))) {
      return ChoicesState.closed;
    }
    if (_sending) return ChoicesState.sending;
    return answers.any((m) => m.error != null)
        ? ChoicesState.failed
        : ChoicesState.closed;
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
