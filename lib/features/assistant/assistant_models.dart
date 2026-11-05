import 'sse_parser.dart';

/// Quem escreveu a mensagem.
enum ChatRole { user, assistant }

/// Ferramenta usada numa resposta.
class ToolUse {
  const ToolUse(this.name, this.state);

  final String name;
  final ToolState state;

  Map<String, Object?> toJson() => {'name': name, 'state': state.name};

  static ToolUse? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final state = ToolState.values
        .where((s) => s.name == json['state'])
        .firstOrNull;
    if (name is! String || state == null) return null;
    return ToolUse(name, state);
  }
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
  });

  final String id;
  final ChatRole role;
  final String text;
  final List<ToolUse> tools;
  final String? attachmentName;
  final bool interrupted;
  final String? error;

  ChatMessage copyWith({
    String? text,
    List<ToolUse>? tools,
    bool? interrupted,
    String? error,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      tools: tools ?? this.tools,
      attachmentName: attachmentName,
      interrupted: interrupted ?? this.interrupted,
      error: error ?? this.error,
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
  };

  static ChatMessage? fromJson(Object? json) {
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
