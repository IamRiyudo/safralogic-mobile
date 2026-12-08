import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import 'assistant_links.dart';
import 'markdown_blocks.dart';

/// Desenha a resposta do assistente. Link externo fica em texto e nunca abre;
/// link para uma tela que o app tem (`/talhoes/7?aba=operacoes`) abre a tela,
/// a mesma do Abrir do cartão; o caminho nunca aparece.
class MarkdownText extends StatefulWidget {
  const MarkdownText(this.source, {super.key});

  final String source;

  @override
  State<MarkdownText> createState() => _MarkdownTextState();
}

class _MarkdownTextState extends State<MarkdownText> {
  /// Os toques dos links desta resposta. O TextSpan não os descarta: quem cria
  /// descarta (documentação do Flutter, TextSpan.recognizer).
  final _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  /// Espaço antes do bloco: título abre uma parte nova; o resto segue o texto.
  double _gapBefore(MdBlock block) => block is MdHeading ? 20 : 12;

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final texts = Theme.of(context).textTheme;
    final base = texts.bodyLarge!.copyWith(color: AppColors.texto);
    final blocks = parseMarkdown(widget.source);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) SizedBox(height: _gapBefore(blocks[i])),
          _block(blocks[i], base, texts),
        ],
      ],
    );
  }

  Widget _block(MdBlock block, TextStyle base, TextTheme texts) {
    return switch (block) {
      MdParagraph(:final spans) => Text.rich(_rich(spans, base)),
      MdHeading(:final level, :final spans) => Semantics(
        header: true,
        child: Text.rich(
          _rich(
            spans,
            (level <= 2 ? texts.titleMedium! : texts.titleSmall!).copyWith(
              color: AppColors.texto,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      MdRule() => const Divider(height: 1),
      MdQuote(:final spans) => Text.rich(
        _rich(spans, base.copyWith(color: AppColors.textoSecundario)),
      ),
      MdList(:final ordered, :final items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      ordered ? '${i + 1}.' : '•',
                      style: base.copyWith(color: AppColors.textoSecundario),
                    ),
                  ),
                  Expanded(child: Text.rich(_rich(items[i], base))),
                ],
              ),
            ),
        ],
      ),
      MdTable(:final headers, :final rows) => _Table(
        headers: headers,
        rows: rows,
        base: base,
        rich: _rich,
      ),
      MdCode(:final text) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.apoio60,
          borderRadius: BorderRadius.circular(AppRadii.button),
          border: Border.all(color: AppColors.divisoria),
        ),
        child: Text(
          text,
          style: base.copyWith(fontFamily: 'monospace', fontSize: 14),
        ),
      ),
    };
  }

  TextSpan _rich(List<MdSpan> spans, TextStyle base) {
    return TextSpan(style: base, children: [for (final s in spans) _span(s)]);
  }

  TextSpan _span(MdSpan s) {
    final open = pageForLink(s.link);
    if (open != null) {
      final recognizer = TapGestureRecognizer()
        ..onTap = () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: open));
      _recognizers.add(recognizer);
      return TextSpan(
        text: s.text,
        recognizer: recognizer,
        style: const TextStyle(
          color: AppColors.marca,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
          decorationColor: AppColors.marca,
        ),
      );
    }
    return TextSpan(
      text: s.text,
      style: TextStyle(
        fontWeight: s.bold ? FontWeight.w600 : null,
        fontStyle: s.italic ? FontStyle.italic : null,
        fontFamily: s.code ? 'monospace' : null,
        backgroundColor: s.code ? AppColors.apoio : null,
      ),
    );
  }
}

/// Tabela no celular: colunas não cabem, então cada linha vira um bloco. A
/// primeira coluna é o título, e as outras vêm com o nome da coluna.
class _Table extends StatelessWidget {
  const _Table({
    required this.headers,
    required this.rows,
    required this.base,
    required this.rich,
  });

  final List<List<MdSpan>> headers;
  final List<List<List<MdSpan>>> rows;
  final TextStyle base;
  final TextSpan Function(List<MdSpan>, TextStyle) rich;

  String _plain(List<MdSpan> spans) => spans.map((s) => s.text).join();

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AppColors.textoSecundario,
      fontWeight: FontWeight.w500,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.field),
        border: Border.all(color: AppColors.divisoria),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rows[r].isNotEmpty)
                    Text.rich(
                      rich(
                        rows[r].first,
                        base.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  for (var c = 1; c < rows[r].length; c++)
                    if (rows[r][c].isNotEmpty) ...[
                      const SizedBox(height: 8),
                      if (c < headers.length && headers[c].isNotEmpty)
                        Text(_plain(headers[c]), style: label),
                      Text.rich(rich(rows[r][c], base)),
                    ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
