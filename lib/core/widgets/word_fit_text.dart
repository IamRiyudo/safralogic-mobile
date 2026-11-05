import 'package:flutter/material.dart';

/// Texto que acompanha a fonte do sistema, mas nunca a ponto de quebrar uma
/// palavra no meio: a escala cresce com a da pessoa só até a palavra mais larga
/// caber na largura disponível. O resto quebra nos espaços, como sempre.
///
/// Serve a títulos e rótulos de uma palavra só ("Agendamento"), que numa tela
/// estreita com fonte 1,6x passariam da largura.
class WordFitText extends StatelessWidget {
  const WordFitText(this.text, {super.key, this.style, this.maxLines, this.overflow});

  /// A largura do texto escalado não é exatamente linear com a escala; 3% de folga.
  static const _margin = 0.97;

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final user = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        var widest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: effective),
            textDirection: TextDirection.ltr,
          )..layout();
          if (painter.width > widest) widest = painter.width;
        }
        final fit = widest == 0 || !constraints.hasBoundedWidth ? double.infinity : constraints.maxWidth / widest * _margin;
        return Text(
          text,
          style: style,
          maxLines: maxLines,
          overflow: overflow,
          textScaler: user.clamp(maxScaleFactor: fit),
        );
      },
    );
  }
}
