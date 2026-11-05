import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import 'markdown_blocks.dart';

/// Desenha a resposta do assistente. Só texto: nenhum link é aberto.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.source, {super.key});

  final String source;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyLarge!
        .copyWith(color: AppColors.texto);
    final blocks = parseMarkdown(source);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _block(blocks[i], base),
        ],
      ],
    );
  }

  Widget _block(MdBlock block, TextStyle base) {
    return switch (block) {
      MdParagraph(:final spans) => Text.rich(_rich(spans, base)),
      MdHeading(:final spans) => Semantics(
        header: true,
        child: Text.rich(
          _rich(spans, base.copyWith(fontWeight: FontWeight.w600)),
        ),
      ),
      MdList(:final ordered, :final items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(ordered ? '${i + 1}.' : '•', style: base),
                  ),
                  Expanded(child: Text.rich(_rich(items[i], base))),
                ],
              ),
            ),
        ],
      ),
      MdCode(:final text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.cartao,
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
    return TextSpan(
      style: base,
      children: [
        for (final s in spans)
          TextSpan(
            text: s.text,
            style: TextStyle(
              fontWeight: s.bold ? FontWeight.w600 : null,
              fontFamily: s.code ? 'monospace' : null,
              backgroundColor: s.code ? AppColors.cartao : null,
            ),
          ),
      ],
    );
  }
}
