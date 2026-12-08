/// Trecho de texto de uma linha, com o estilo que o markdown pediu.
class MdSpan {
  const MdSpan(
    this.text, {
    this.bold = false,
    this.code = false,
    this.italic = false,
    this.link,
  });

  final String text;
  final bool bold;
  final bool code;
  final bool italic;

  /// Caminho de uma tela do portal (`/talhoes/7?aba=operacoes`) que o texto
  /// cita. Quem desenha decide se o app abre essa tela; o caminho nunca aparece.
  final String? link;

  bool get isPlain => !bold && !italic && !code && link == null;

  @override
  bool operator ==(Object other) =>
      other is MdSpan &&
      other.text == text &&
      other.bold == bold &&
      other.code == code &&
      other.italic == italic &&
      other.link == link;

  @override
  int get hashCode => Object.hash(text, bold, code, italic, link);

  @override
  String toString() =>
      'MdSpan($text${bold ? ', bold' : ''}${code ? ', code' : ''}'
      '${italic ? ', italic' : ''}${link != null ? ', link: $link' : ''})';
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

/// Filete entre partes da resposta.
class MdRule extends MdBlock {
  const MdRule();
}

/// Citação.
class MdQuote extends MdBlock {
  const MdQuote(this.spans);

  final List<MdSpan> spans;
}

/// Tabela: no celular cada linha vira um bloco, com o nome de cada coluna.
class MdTable extends MdBlock {
  const MdTable({required this.headers, required this.rows});

  final List<List<MdSpan>> headers;
  final List<List<List<MdSpan>>> rows;
}

// O itálico com sublinhado segue o CommonMark (spec, "Emphasis and strong
// emphasis"): `_foo bar_` é itálico, mas sublinhado no meio da palavra
// (`nome_do_talhao`) ou com espaço por dentro (`a _ b _`) continua texto.
//
// Barra antes de pontuação ASCII é escape (spec, "Backslash escapes"): a
// pontuação aparece sem a barra e perde o sentido de marcação (`\*` não abre
// itálico). Dentro do código em linha, a barra fica: o código casa primeiro.
final _inline = RegExp(
  r'\*\*(.+?)\*\*|__(.+?)__|`([^`\n]+)`|(?<![*\w])\*([^*\n]+)\*(?!\*)'
  r'|(?<![\wÀ-ÿ_])_(?![\s_])([^_\n]+?)(?<![\s_])_(?![\wÀ-ÿ_])'
  '|$_escapeSource',
);
const _escapeSource = r'\\([!-/:-@\[-`{-~])';
final _escape = RegExp(_escapeSource);

/// O texto sem as barras de escape, para o miolo do negrito e do itálico.
String _unescape(String text) => text.replaceAllMapped(_escape, (m) => m[1]!);
// O analisador não conhece \p{} com unicode: true, e o teste prova que funciona.
final _emoji = RegExp(
  // ignore: valid_regexps
  r'(?:\p{Extended_Pictographic}|[\u{1F1E6}-\u{1F1FF}])\uFE0F?\u200D?\s*',
  unicode: true,
);
final _rule = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');
final _quote = RegExp(r'^\s*>\s?(.*)$');
final _tableDivider = RegExp(r'^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$');
final _link = RegExp(r'\[([^\]\n]+)\]\(([^)\s]+)\)');
final _heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*)$');
final _bullet = RegExp(r'^\s*[-*•]\s+(.*)$');
final _numbered = RegExp(r'^\s*\d+[.)]\s+(.*)$');
final _fence = RegExp(r'^\s*```');

/// Divide uma linha de tabela nas colunas, sem as barras das pontas.
List<String> _tableCells(String line) {
  var text = line.trim();
  if (text.startsWith('|')) text = text.substring(1);
  if (text.endsWith('|')) text = text.substring(0, text.length - 1);
  return text.split('|').map((c) => c.trim()).toList();
}

/// Negrito, itálico, código e link em linha. Emoji do modelo sai: na tela do
/// produto ícone é da biblioteca, nunca emoji. Link externo vira "texto
/// (endereço)": o app mostra o endereço e nunca o abre. Link para uma tela do
/// portal (`/talhoes/7`) vira o texto com o destino em [MdSpan.link], sem o
/// caminho à vista.
List<MdSpan> parseInline(String text) {
  final source = text.replaceAll(_emoji, '');
  final spans = <MdSpan>[];
  var cursor = 0;
  for (final m in _link.allMatches(source)) {
    if (m.start > cursor) {
      _appendStyled(spans, source.substring(cursor, m.start));
    }
    final label = m[1]!;
    final target = m[2]!;
    if (target.startsWith('/')) {
      spans.add(MdSpan(_unescape(label), link: target));
    } else {
      _appendStyled(spans, '$label ($target)');
    }
    cursor = m.end;
  }
  if (cursor < source.length) _appendStyled(spans, source.substring(cursor));
  return spans;
}

/// Acrescenta o negrito, o itálico e o código de um trecho sem link.
void _appendStyled(List<MdSpan> spans, String plain) {
  // Texto simples vizinho (antes e depois de um escape) vira um trecho só.
  void addPlain(String piece) {
    if (piece.isEmpty) return;
    final last = spans.isEmpty ? null : spans.last;
    if (last != null && last.isPlain) {
      spans[spans.length - 1] = MdSpan(last.text + piece);
    } else {
      spans.add(MdSpan(piece));
    }
  }

  var cursor = 0;
  for (final m in _inline.allMatches(plain)) {
    if (m.start > cursor) addPlain(plain.substring(cursor, m.start));
    final bold = m[1] ?? m[2];
    if (bold != null) {
      spans.add(MdSpan(_unescape(bold), bold: true));
    } else if ((m[4] ?? m[5]) != null) {
      spans.add(MdSpan(_unescape((m[4] ?? m[5])!), italic: true));
    } else if (m[6] != null) {
      addPlain(m[6]!);
    } else {
      spans.add(MdSpan(m[3]!, code: true));
    }
    cursor = m.end;
  }
  if (cursor < plain.length) addPlain(plain.substring(cursor));
}

/// Subconjunto de markdown da resposta do assistente: parágrafo, título, lista,
/// citação, filete, tabela, bloco de código e, em linha, negrito, itálico e
/// código. Tolera o texto pela metade, como chega no meio do stream: tabela que
/// ainda não recebeu a linha de separação fica oculta até completar.
List<MdBlock> parseMarkdown(String source) {
  final blocks = <MdBlock>[];
  final lines = source.replaceAll('\r\n', '\n').split('\n');
  final paragraph = <String>[];
  List<List<MdSpan>>? list;
  var ordered = false;
  List<String>? code;

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    // Quebra de linha do markdown é só espaço: a tela decide onde quebrar.
    blocks.add(MdParagraph(parseInline(paragraph.join(' '))));
    paragraph.clear();
  }

  void flushList() {
    if (list == null) return;
    blocks.add(MdList(ordered: ordered, items: list!));
    list = null;
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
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
    if (line.contains('|')) {
      final isLast = i == lines.length - 1;
      final divides =
          !isLast &&
          lines[i + 1].contains('-') &&
          _tableDivider.hasMatch(lines[i + 1]);
      if (divides) {
        flushParagraph();
        flushList();
        final headers = _tableCells(line).map(parseInline).toList();
        final rows = <List<List<MdSpan>>>[];
        i += 2;
        while (i < lines.length && lines[i].contains('|')) {
          rows.add(_tableCells(lines[i]).map(parseInline).toList());
          i++;
        }
        i--;
        blocks.add(MdTable(headers: headers, rows: rows));
        continue;
      }
      // Início de tabela ainda no stream: espera a próxima linha chegar.
      if (isLast && line.trimLeft().startsWith('|')) continue;
    }
    if (_rule.hasMatch(line)) {
      flushParagraph();
      flushList();
      blocks.add(const MdRule());
      continue;
    }
    final quote = _quote.firstMatch(line);
    if (quote != null) {
      flushParagraph();
      flushList();
      blocks.add(MdQuote(parseInline(quote[1]!.trim())));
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
