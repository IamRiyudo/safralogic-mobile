/// Trecho de texto de uma linha, com o estilo que o markdown pediu.
class MdSpan {
  const MdSpan(this.text, {this.bold = false, this.code = false});

  final String text;
  final bool bold;
  final bool code;

  @override
  bool operator ==(Object other) =>
      other is MdSpan &&
      other.text == text &&
      other.bold == bold &&
      other.code == code;

  @override
  int get hashCode => Object.hash(text, bold, code);

  @override
  String toString() =>
      'MdSpan($text${bold ? ', bold' : ''}${code ? ', code' : ''})';
}

sealed class MdBlock {
  const MdBlock();
}

class MdParagraph extends MdBlock {
  const MdParagraph(this.spans);

  final List<MdSpan> spans;
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.spans);

  final int level;
  final List<MdSpan> spans;
}

class MdList extends MdBlock {
  const MdList({required this.ordered, required this.items});

  final bool ordered;
  final List<List<MdSpan>> items;
}

class MdCode extends MdBlock {
  const MdCode(this.text);

  final String text;
}

final _inline = RegExp(r'\*\*(.+?)\*\*|__(.+?)__|`([^`\n]+)`');
final _link = RegExp(r'\[([^\]\n]+)\]\(([^)\s]+)\)');
final _heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*)$');
final _bullet = RegExp(r'^\s*[-*•]\s+(.*)$');
final _numbered = RegExp(r'^\s*\d+[.)]\s+(.*)$');
final _fence = RegExp(r'^\s*```');

/// Negrito e código em linha. Link vira "texto (endereço)": o app só mostra o
/// endereço, nunca o abre (o que vem do modelo é texto).
List<MdSpan> parseInline(String text) {
  final plain = text.replaceAllMapped(_link, (m) => '${m[1]} (${m[2]})');
  final spans = <MdSpan>[];
  var cursor = 0;
  for (final m in _inline.allMatches(plain)) {
    if (m.start > cursor) spans.add(MdSpan(plain.substring(cursor, m.start)));
    final bold = m[1] ?? m[2];
    if (bold != null) {
      spans.add(MdSpan(bold, bold: true));
    } else {
      spans.add(MdSpan(m[3]!, code: true));
    }
    cursor = m.end;
  }
  if (cursor < plain.length) spans.add(MdSpan(plain.substring(cursor)));
  return spans;
}

/// Subconjunto de markdown da resposta do assistente: parágrafo, título, lista
/// (com marcador ou numerada), bloco de código e, em linha, negrito e código.
/// Não há pacote de markdown no app; tabela e itálico aparecem como texto.
/// Tolera o texto pela metade, como chega no meio do stream.
List<MdBlock> parseMarkdown(String source) {
  final blocks = <MdBlock>[];
  final lines = source.replaceAll('\r\n', '\n').split('\n');
  final paragraph = <String>[];
  List<List<MdSpan>>? list;
  var ordered = false;
  List<String>? code;

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(MdParagraph(parseInline(paragraph.join('\n'))));
    paragraph.clear();
  }

  void flushList() {
    if (list == null) return;
    blocks.add(MdList(ordered: ordered, items: list!));
    list = null;
  }

  for (final line in lines) {
    if (code != null) {
      if (_fence.hasMatch(line)) {
        blocks.add(MdCode(code.join('\n')));
        code = null;
      } else {
        code.add(line);
      }
      continue;
    }
    if (_fence.hasMatch(line)) {
      flushParagraph();
      flushList();
      code = [];
      continue;
    }
    if (line.trim().isEmpty) {
      flushParagraph();
      flushList();
      continue;
    }
    final heading = _heading.firstMatch(line);
    if (heading != null) {
      flushParagraph();
      flushList();
      blocks.add(
        MdHeading(heading[1]!.length, parseInline(heading[2]!.trim())),
      );
      continue;
    }
    final bullet = _bullet.firstMatch(line);
    final number = _numbered.firstMatch(line);
    final item = bullet ?? number;
    if (item != null) {
      flushParagraph();
      final isOrdered = bullet == null;
      if (list != null && ordered != isOrdered) flushList();
      ordered = isOrdered;
      (list ??= []).add(parseInline(item[1]!.trim()));
      continue;
    }
    flushList();
    paragraph.add(line.trim());
  }
  // Cerca de código ainda aberta (stream no meio): mostra o que já chegou.
  if (code != null) blocks.add(MdCode(code.join('\n')));
  flushParagraph();
  flushList();
  return blocks;
}
