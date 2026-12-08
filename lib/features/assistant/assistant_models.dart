import 'sse_parser.dart';

/// Quem escreveu a mensagem.
enum ChatRole { user, assistant }

/// Ferramenta usada numa resposta. [label], [loading] e [icon] vêm do servidor;
/// sem eles, o cartão mostra o texto genérico, nunca o nome técnico.
class ToolUse {
  const ToolUse(
    this.name,
    this.state, {
    this.label,
    this.loading,
    this.icon,
  });

  final String name;
  final ToolState state;
  final String? label;
  final String? loading;
  final String? icon;

  Map<String, Object?> toJson() => {
    'name': name,
    'state': state.name,
    'label': ?label,
    'loading': ?loading,
    'icon': ?icon,
  };

  static ToolUse? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final state = ToolState.values
        .where((s) => s.name == json['state'])
        .firstOrNull;
    if (name is! String || state == null) return null;
    return ToolUse(
      name,
      state,
      label: json['label'] is String ? json['label'] as String : null,
      loading: json['loading'] is String ? json['loading'] as String : null,
      icon: json['icon'] is String ? json['icon'] as String : null,
    );
  }
}

/// O clique da pessoa no cartão: os três caminhos do servidor
/// (`/ai/actions/{id}/confirm`, `/cancel` e `/undo`).
enum ActionDecision {
  confirm('confirm'),
  cancel('cancel'),
  undo('undo');

  const ActionDecision(this.path);

  final String path;
}

/// Ciclo do cartão, num enum só: as transições ficam no controle, sem uma classe
/// por estado. `superseded` é quando o assistente propõe outra coisa antes do
/// clique: o servidor guarda uma proposta por pessoa, então a anterior deixa de valer.
enum PendingActionState {
  waiting,
  sending,
  saved,
  cancelled,
  undone,
  expired,
  failed,
  superseded,
}

/// O cartão de Confirmar de uma resposta: a proposta e em que pé ela está.
class ActionCard {
  const ActionCard({
    required this.action,
    this.state = PendingActionState.waiting,
    this.deciding,
    this.message,
    this.undoId,
    this.link,
  });

  final PendingAction action;
  final PendingActionState state;

  /// O que está indo ao servidor agora; só tem valor em `sending`.
  final ActionDecision? deciding;

  /// Texto do servidor sobre o desfecho, ou o motivo da falha de sinal.
  final String? message;

  /// Id da ação que desfaz o que foi gravado; ausente quando não há volta.
  final String? undoId;

  /// Caminho da tela do registro gravado (`/talhoes/7`), para o Abrir.
  final String? link;

  /// O Confirmar e o Descartar aparecem: esperando o clique, ou enviando um deles.
  bool get isOpen =>
      state == PendingActionState.waiting ||
      (state == PendingActionState.sending && deciding != ActionDecision.undo);

  /// Já gravou: mostra o Desfazer, ou o envio dele.
  bool get isSaved =>
      state == PendingActionState.saved ||
      (state == PendingActionState.sending && deciding == ActionDecision.undo);

  ActionCard copyWith({
    PendingActionState? state,
    Object? deciding = _keep,
    Object? message = _keep,
    Object? undoId = _keep,
    Object? link = _keep,
  }) {
    return ActionCard(
      action: action,
      state: state ?? this.state,
      deciding: identical(deciding, _keep)
          ? this.deciding
          : deciding as ActionDecision?,
      message: identical(message, _keep) ? this.message : message as String?,
      undoId: identical(undoId, _keep) ? this.undoId : undoId as String?,
      link: identical(link, _keep) ? this.link : link as String?,
    );
  }

  Map<String, Object?> toJson() => {
    'action': action.toJson(),
    'state': state.name,
    'message': message,
    'undoId': undoId,
    'link': link,
  };

  static ActionCard? fromJson(Object? json, DateTime now) {
    if (json is! Map) return null;
    final raw = json['action'];
    if (raw is! Map) return null;
    final action = PendingAction.fromJson(raw);
    if (action == null) return null;
    final saved = PendingActionState.values
        .where((s) => s.name == json['state'])
        .firstOrNull;
    if (saved == null) return null;
    final message = json['message'];
    final undoId = json['undoId'];
    final link = json['link'];
    // Ao reabrir, cartão que ficou esperando não mostra Confirmar de novo: a
    // proposta vence em minutos. `sending` também fecha: não dá para saber se a
    // gravação chegou, e pedir de novo é seguro nos dois casos.
    final stale =
        saved == PendingActionState.sending ||
        (saved == PendingActionState.waiting && !action.expiresAt.isAfter(now));
    return ActionCard(
      action: action,
      state: stale ? PendingActionState.expired : saved,
      message: message is String ? message : null,
      undoId: undoId is String ? undoId : null,
      link: link is String ? link : null,
    );
  }
}

const Object _keep = Object();

/// Em que pé está a pergunta de escolha de uma resposta (`SituacaoEscolhas` do web).
enum ChoicesState {
  /// É a última mensagem, esperando o toque.
  open,

  /// A pessoa escolheu e a resposta ainda está chegando.
  sending,

  /// A resposta seguinte deu erro antes de trazer conteúdo: dá para tocar de novo.
  failed,

  /// A conversa seguiu.
  closed,
}

/// Uma mensagem da conversa (`MensagemChat` do web).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    this.text = '',
    this.tools = const [],
    this.attachmentName,
    this.interrupted = false,
    this.error,
    this.action,
    this.choices = const [],
  });

  final String id;
  final ChatRole role;
  final String text;
  final List<ToolUse> tools;
  final String? attachmentName;
  final bool interrupted;
  final String? error;

  /// O cartão de Confirmar desta resposta, quando o assistente propôs uma ação.
  final ActionCard? action;

  /// Os botões de escolha desta resposta, quando o nome não bateu com um registro só.
  final List<Choice> choices;

  ChatMessage copyWith({
    String? text,
    List<ToolUse>? tools,
    bool? interrupted,
    String? error,
    ActionCard? action,
    List<Choice>? choices,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      tools: tools ?? this.tools,
      attachmentName: attachmentName,
      interrupted: interrupted ?? this.interrupted,
      error: error ?? this.error,
      action: action ?? this.action,
      choices: choices ?? this.choices,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'role': role.name,
    'text': text,
    'tools': [for (final t in tools) t.toJson()],
    'attachmentName': attachmentName,
    'interrupted': interrupted,
    'error': error,
    if (action != null) 'action': action!.toJson(),
    if (choices.isNotEmpty) 'choices': [for (final c in choices) c.toJson()],
  };

  static ChatMessage? fromJson(Object? json, {DateTime? now}) {
    if (json is! Map) return null;
    final id = json['id'];
    final role = ChatRole.values
        .where((r) => r.name == json['role'])
        .firstOrNull;
    final text = json['text'];
    if (id is! String || role == null || text is! String) return null;
    final rawTools = json['tools'];
    final attachment = json['attachmentName'];
    final error = json['error'];
    return ChatMessage(
      id: id,
      role: role,
      text: text,
      tools: [
        if (rawTools is List)
          for (final t in rawTools) ?ToolUse.fromJson(t),
      ],
      attachmentName: attachment is String ? attachment : null,
      interrupted: json['interrupted'] == true,
      error: error is String ? error : null,
      action: ActionCard.fromJson(json['action'], now ?? DateTime.now()),
      choices: json['choices'] is List
          ? Choice.listFromJson(json['choices'] as List)
          : const [],
    );
  }
}

/// Arquivo escolhido para a próxima pergunta, já em base64 puro.
class Attachment {
  const Attachment({
    required this.name,
    required this.base64,
    required this.mimeType,
  });

  final String name;
  final String base64;
  final String mimeType;
}
