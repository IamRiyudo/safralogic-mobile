import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Palavras que não cabem na largura do próprio texto e, por isso, quebram no
/// meio (ou são cortadas). Compara, para cada parágrafo na tela, a palavra mais
/// larga medida com o mesmo estilo e a mesma escala com a largura do parágrafo.
List<String> brokenWords(WidgetTester tester) {
  final broken = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject;
    if (paragraph is! RenderParagraph) continue;
    final span = paragraph.text;
    final plain = span.toPlainText();
    if (plain.trim().isEmpty) continue;
    for (final word in plain.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: span.style),
        textScaler: paragraph.textScaler,
        textDirection: TextDirection.ltr,
      )..layout();
      if (painter.width > paragraph.size.width + 0.5) broken.add(word);
    }
  }
  return broken;
}

/// Carrega a Inter do app: o teste usaria a fonte quadrada padrão, de glifos
/// bem mais largos, e mediria um texto que não existe no aparelho.
Future<void> loadInter() async {
  final loader = FontLoader('Inter');
  for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Inter-$name.ttf'));
  }
  await loader.load();
}
