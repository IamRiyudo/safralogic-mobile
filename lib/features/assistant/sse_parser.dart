import 'dart:convert';

/// Estado de uma ferramenta que o assistente chamou (`EstadoFerramenta` do web).
enum ToolState { running, done, failed }

/// Evento já interpretado do stream do assistente.
sealed class AssistantEvent {
  const AssistantEvent();
}

/// Pedaço de texto da resposta.
class TextDelta extends AssistantEvent {
  const TextDelta(this.text);

  final String text;
}

/// Uma ferramenta começou, terminou ou falhou. O servidor é a fonte do nome em
/// português: [label], [loading] e [icon] chegam no evento e são opcionais.
class ToolEvent extends AssistantEvent {
  const ToolEvent(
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
}

/// O que a ação proposta faz; a lista é fechada (`MAPA_TIPO_ACAO` do web): tipo
/// que o app não conhece nunca vira cartão com Confirmar.
enum PendingActionType {
  create('CREATE'),
  update('UPDATE'),
  schedule('SCHEDULE'),
  reschedule('RESCHEDULE');

  const PendingActionType(this.wire);

  final String wire;
}

/// Ação que o assistente propôs e que só grava depois do Confirmar. O servidor
/// guarda o que será gravado; o app só leva o id de volta.
class PendingAction {
  const PendingAction({
    required this.id,
    required this.type,
    required this.summary,
    required this.expiresAt,
    this.needsDocument = false,
  });

  final String id;
  final PendingActionType type;

  /// O cartão pede o CPF/CNPJ (`requiredInput: DOCUMENT`): a pessoa digita no
  /// campo do cartão e o número vai direto ao servidor no Confirmar, sem passar
  /// pelo assistente (LGPD, art. 6º, III: só o necessário vai ao modelo).
  final bool needsDocument;

  /// Linhas prontas do servidor: "Campo: valor" ou "Campo: antes → depois".
  final List<String> summary;

  /// Instante em que o servidor descarta a proposta.
  final DateTime expiresAt;

  /// Valida campo a campo; `null` se faltar algo ou o tipo não for conhecido.
  static PendingAction? fromJson(Map<Object?, Object?> json) {
    final id = json['id'];
    final type = PendingActionType.values
        .where((t) => t.wire == json['type'])
        .firstOrNull;
    final summary = json['summary'];
    final expiresAt = json['expiresAt'];
    if (id is! String || id.isEmpty || type == null) return null;
    if (summary is! List || !summary.every((l) => l is String)) return null;
    if (expiresAt is! String) return null;
    final deadline = DateTime.tryParse(expiresAt);
    if (deadline == null) return null;
    return PendingAction(
      id: id,
      type: type,
      summary: List<String>.from(summary),
      expiresAt: deadline,
      needsDocument: json['requiredInput'] == 'DOCUMENT',
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.wire,
    'summary': summary,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'requiredInput': needsDocument ? 'DOCUMENT' : null,
  };
}

/// Uma opção do botão de escolha. O toque envia [value], o pedido inteiro, e não só o rótulo.
class Choice {
  const Choice({required this.label, required this.value, this.detail});

  final String label;
  final String value;

  /// O dado que diferencia opções de mesmo nome; só quando há.
  final String? detail;

  /// Item incompleto (sem rótulo ou sem valor) é descartado, nunca um botão mudo.
  static List<Choice> listFromJson(List<Object?> items) => [
    for (final item in items)
      if (item is Map &&
          item['label'] is String &&
          (item['label'] as String).isNotEmpty &&
          item['value'] is String &&
          (item['value'] as String).isNotEmpty)
        Choice(
          label: item['label'] as String,
          value: item['value'] as String,
          detail:
              item['detail'] is String && (item['detail'] as String).isNotEmpty
              ? item['detail'] as String
              : null,
        ),
  ];

  Map<String, Object?> toJson() => {
    'label': label,
    'value': value,
    'detail': detail,
  };
}

/// O assistente propôs uma ação e espera o clique.
class PendingActionEvent extends AssistantEvent {
  const PendingActionEvent(this.action);

  final PendingAction action;
}

/// O nome digitado não bateu com um registro só: o assistente oferece as opções.
class ChoicesEvent extends AssistantEvent {
  const ChoicesEvent(this.items);

  final List<Choice> items;
}

const _toolEvents = {
  'tool_start': ToolState.running,
  'tool_done': ToolState.done,
  'tool_error': ToolState.failed,
};

/// Interpreta uma linha SSE (`interpretarLinha` do web). Devolve `null` em três
/// casos de propósito: linha sem `data:`, JSON malformado (nunca vira texto cru
/// na resposta) e os eventos `thinking` e `done`, que o cliente ignora: o fim da
/// resposta é o fechamento do stream, o backend nunca manda `[DONE]`.
AssistantEvent? parseSseLine(String line) {
  if (!line.startsWith('data:')) return null;
  final payload = line.substring(5);
  if (payload.trim().isEmpty) return null;

  final Object? json;
  try {
    json = jsonDecode(payload);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, dynamic>) return null;

  final delta = json['delta'];
  if (delta is String) return TextDelta(delta);

  final event = json['event'];
  if (event == 'pending_action') return _pendingAction(json);
  if (event == 'choices') return _choices(json);
  final tool = json['tool'];
  if (event is String && tool is String) {
    final state = _toolEvents[event];
    if (state != null) {
      return ToolEvent(
        tool,
        state,
        label: _text(json['label']),
        loading: _text(json['loading']),
        icon: _text(json['icon']),
      );
    }
  }
  return null;
}

/// Campo de texto opcional do evento: vazio ou de outro tipo conta como ausente.
String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// Evento de ação malformado some em vez de virar um cartão com Confirmar
/// apontando para id vazio.
AssistantEvent? _pendingAction(Map<String, dynamic> json) {
  final action = PendingAction.fromJson(json);
  return action == null ? null : PendingActionEvent(action);
}

AssistantEvent? _choices(Map<String, dynamic> json) {
  final items = json['items'];
  if (items is! List) return null;
  final choices = Choice.listFromJson(items);
  return choices.isEmpty ? null : ChoicesEvent(choices);
}

/// Bytes do corpo da resposta → eventos. O decodificador UTF-8 guarda estado
/// entre os pedaços (um acento partido entre dois pacotes não vira lixo) e o
/// [LineSplitter] guarda a linha incompleta até chegar o `\n`; no fim do stream
/// ele entrega também a última linha sem quebra.
Stream<AssistantEvent> parseAssistantStream(Stream<List<int>> bytes) async* {
  // O corpo do Dio é Stream<Uint8List>; o decodificador é de List<int>.
  final lines = bytes
      .cast<List<int>>()
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());
  await for (final line in lines) {
    final event = parseSseLine(line);
    if (event != null) yield event;
  }
}
