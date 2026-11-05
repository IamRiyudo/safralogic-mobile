import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/assistant/assistant_widgets.dart';
import 'package:safralogic_mobile/features/assistant/markdown_blocks.dart';
import 'package:safralogic_mobile/features/assistant/markdown_text.dart';
import 'package:safralogic_mobile/features/assistant/assistant_models.dart';
import 'package:safralogic_mobile/features/assistant/sse_parser.dart';
import 'package:safralogic_mobile/features/assistant/tool_info.dart';

void main() {
  group('markdown', () {
    test('parágrafo, negrito e código em linha', () {
      final blocks = parseMarkdown('Use **40 kg** de `P2O5`.');
      final p = blocks.single as MdParagraph;
      expect(p.spans, [
        const MdSpan('Use '),
        const MdSpan('40 kg', bold: true),
        const MdSpan(' de '),
        const MdSpan('P2O5', code: true),
        const MdSpan('.'),
      ]);
    });

    test('lista com marcador e lista numerada são blocos separados', () {
      final blocks = parseMarkdown('- a\n- **b**\n\n1. um\n2. dois');
      final bullets = blocks[0] as MdList;
      final numbered = blocks[1] as MdList;
      expect(bullets.ordered, isFalse);
      expect(bullets.items.length, 2);
      expect(bullets.items[1].single.bold, isTrue);
      expect(numbered.ordered, isTrue);
      expect(numbered.items.length, 2);
    });

    test('título e cerca de código; cerca aberta no meio do stream mostra o que chegou', () {
      final blocks = parseMarkdown('## Resultado\n\n```\nlinha 1\n\nlinha 3');
      expect((blocks[0] as MdHeading).level, 2);
      expect((blocks[1] as MdCode).text, 'linha 1\n\nlinha 3');
    });

    test('link vira texto com o endereço, nunca um alvo clicável', () {
      final p =
          parseMarkdown('Veja [a bula](https://exemplo.test/x)').single
              as MdParagraph;
      expect(
        p.spans.map((s) => s.text).join(),
        'Veja a bula (https://exemplo.test/x)',
      );
    });

    testWidgets(
      'HTML e link do modelo aparecem como texto, sem gesto de toque',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: MarkdownText(
                '<script>alert(1)</script> [clique](javascript:void)',
              ),
            ),
          ),
        );
        expect(
          find.textContaining('<script>alert(1)</script>', findRichText: true),
          findsOneWidget,
        );
        var recognizers = 0;
        tester.widgetList<RichText>(find.byType(RichText)).forEach((r) {
          r.text.visitChildren((span) {
            if (span is TextSpan && span.recognizer != null) recognizers++;
            return true;
          });
        });
        expect(recognizers, 0);
      },
    );
  });

  group('ferramentas', () {
    test('agrupa por nome: rodando vence falha, falha vence concluída', () {
      final grouped = groupTools(const [
        ToolUse('a', ToolState.done),
        ToolUse('b', ToolState.done),
        ToolUse('a', ToolState.failed),
        ToolUse('b', ToolState.running),
        ToolUse('a', ToolState.done),
      ]);
      expect(grouped.map((t) => t.name), ['a', 'b']);
      expect(grouped[0].state, ToolState.failed);
      expect(grouped[1].state, ToolState.running);
    });

    test('fechamento acerta a última chamada rodando do mesmo nome', () {
      var tools = <ToolUse>[];
      tools = applyToolEvent(
        tools,
        const ToolEvent('listFields', ToolState.running),
      );
      tools = applyToolEvent(
        tools,
        const ToolEvent('listFields', ToolState.running),
      );
      tools = applyToolEvent(
        tools,
        const ToolEvent('listFields', ToolState.done),
      );
      expect(tools.map((t) => t.state), [ToolState.running, ToolState.done]);
    });

    test('fechamento sem início vira um registro novo', () {
      final tools = applyToolEvent(
        const [],
        const ToolEvent('x', ToolState.done),
      );
      expect(tools.single.state, ToolState.done);
    });

    test('ferramenta desconhecida usa o nome técnico e ícone genérico', () {
      expect(toolInfo('novaFerramenta').label, 'novaFerramenta');
      expect(toolInfo('listFields').label, 'Lista de talhões');
    });

    testWidgets('cartão diz o estado em texto, não só em cor', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ToolCard(tool: ToolUse('listFields', ToolState.failed)),
          ),
        ),
      );
      expect(find.text('Lista de talhões'), findsOneWidget);
      expect(find.text('Falhou'), findsOneWidget);
    });
  });
}
