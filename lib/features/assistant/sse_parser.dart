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

/// Uma ferramenta começou, terminou ou falhou.
class ToolEvent extends AssistantEvent {
  const ToolEvent(this.name, this.state);

  final String name;
  final ToolState state;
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
  final tool = json['tool'];
  if (event is String && tool is String) {
    final state = _toolEvents[event];
    if (state != null) return ToolEvent(tool, state);
  }
  return null;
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
