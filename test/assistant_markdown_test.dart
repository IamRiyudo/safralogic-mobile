import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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

    test('tabela vira linhas com colunas, sem as barras', () {
      final blocks = parseMarkdown(
        '| Área | O que faço |\n|---|---|\n| Agronomia | Diagnóstico |',
      );
      final table = blocks.single as MdTable;
      expect(table.headers[1].single.text, 'O que faço');
      expect(table.rows.single[0].single.text, 'Agronomia');
      expect(table.rows.single[1].single.text, 'Diagnóstico');
    });

    test('tabela ainda no stream fica oculta, sem barras cruas', () {
      expect(parseMarkdown('Veja:\n\n| Área | O que'), hasLength(1));
    });

    test('filete vira bloco e emoji do modelo sai', () {
      final blocks = parseMarkdown('Texto\n\n---\n\n🌱 Agronomia');
      expect(blocks[1], isA<MdRule>());
      expect((blocks[2] as MdParagraph).spans.single.text, 'Agronomia');
    });

    test('quebra de linha simples não corta a frase', () {
      final p = parseMarkdown('primeira parte\nsegunda parte').single;
      expect(
        (p as MdParagraph).spans.single.text,
        'primeira parte segunda parte',
      );
    });

    // CommonMark: `_foo bar_` é itálico; `foo_bar_baz` (sublinhado no meio da palavra) não é.
    test('itálico com sublinhado, como os prompts pedem ao modelo', () {
      final spans = parseInline(
        'diga algo como: _"Quero reagendar o plantio do Talhão 01."_',
      );
      expect(spans.first, const MdSpan('diga algo como: '));
      expect(
        spans.last,
        const MdSpan('"Quero reagendar o plantio do Talhão 01."', italic: true),
      );
    });

    test('sublinhado no meio da palavra continua texto', () {
      final spans = parseInline('o campo nome_do_talhao e a_b_c');
      expect(spans.single, const MdSpan('o campo nome_do_talhao e a_b_c'));
    });

    test('sublinhado com espaço por dentro não abre itálico', () {
      final spans = parseInline('a _ b _ c');
      expect(spans.single, const MdSpan('a _ b _ c'));
    });

    // CommonMark, "Backslash escapes": pontuação ASCII depois da barra sai
    // sem a barra, fora do código. O backend escapa parênteses no clima e na
    // calagem, e o app mostrava "\(PRNT 80%\)".
    test('barra antes de pontuação some e a pontuação fica', () {
      final spans = parseInline(r'Calcário \(PRNT 80%\): 2,5 t/ha');
      expect(spans.single, const MdSpan('Calcário (PRNT 80%): 2,5 t/ha'));
    });

    test('asterisco escapado não abre itálico', () {
      final spans = parseInline(r'\*não é itálico\*');
      expect(spans.single, const MdSpan('*não é itálico*'));
    });

    test('escape dentro do negrito também some', () {
      final spans = parseInline(r'**dose \(t/ha\)**');
      expect(spans.single, const MdSpan('dose (t/ha)', bold: true));
    });

    test('dentro do código a barra fica, como manda a spec', () {
      final spans = parseInline(r'`a\(b`');
      expect(spans.single, const MdSpan(r'a\(b', code: true));
    });

    test('barra antes de letra continua texto', () {
      final spans = parseInline(r'pasta C:\laudos');
      expect(spans.single, const MdSpan(r'pasta C:\laudos'));
    });

    test('itálico sem confundir com lista nem negrito', () {
      final spans = parseInline('*nota* e **forte**');
      expect(spans.first, const MdSpan('nota', italic: true));
      expect(spans.last, const MdSpan('forte', bold: true));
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

    // O resultado da safra manda "[Abrir as operações](/talhoes/1?aba=operacoes)":
    // no app saía "Abrir as operações (/talhoes/1?aba=operacoes)", um caminho
    // cru que não abria nada (08/12/2026).
    test('link para tela do portal guarda o destino, sem o caminho no texto', () {
      final spans = parseInline(
        '2 operações sem custo. [Abrir as operações](/talhoes/1?aba=operacoes)',
      );
      expect(
        spans.last,
        const MdSpan('Abrir as operações', link: '/talhoes/1?aba=operacoes'),
      );
      expect(spans.map((s) => s.text).join(), isNot(contains('/talhoes')));
    });

    int recognizersIn(WidgetTester tester) {
      var count = 0;
      tester.widgetList<RichText>(find.byType(RichText)).forEach((r) {
        r.text.visitChildren((span) {
          if (span is TextSpan && span.recognizer != null) count++;
          return true;
        });
      });
      return count;
    }

    testWidgets('link para a ficha do talhão vira um toque, sem o caminho', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MarkdownText(
              '[Abrir as operações](/talhoes/1?aba=operacoes)',
            ),
          ),
        ),
      );
      expect(
        find.text('Abrir as operações', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('/talhoes', findRichText: true), findsNothing);
      expect(recognizersIn(tester), 1);
    });

    testWidgets('caminho do portal que o app não abre fica só no texto', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MarkdownText('Veja [o estoque](/estoque).')),
        ),
      );
      expect(find.text('Veja o estoque.', findRichText: true), findsOneWidget);
      expect(recognizersIn(tester), 0);
    });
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

    test('o fechamento herda o rótulo da entrada que estava rodando', () {
      var tools = applyToolEvent(
        const [],
        const ToolEvent(
          'updateFarm',
          ToolState.running,
          label: 'Edição de fazenda',
          loading: 'Preparando a edição da fazenda…',
          icon: 'pencil',
        ),
      );
      tools = applyToolEvent(
        tools,
        const ToolEvent('updateFarm', ToolState.done),
      );
      expect(tools.single.state, ToolState.done);
      expect(tools.single.label, 'Edição de fazenda');
      expect(tools.single.icon, 'pencil');
    });

    test('ToolUse guarda label, loading e icon ao salvar e ler', () {
      const use = ToolUse(
        'updateFarm',
        ToolState.done,
        label: 'Edição de fazenda',
        loading: 'Preparando a edição da fazenda…',
        icon: 'pencil',
      );
      final back = ToolUse.fromJson(use.toJson())!;
      expect(back.label, 'Edição de fazenda');
      expect(back.loading, 'Preparando a edição da fazenda…');
      expect(back.icon, 'pencil');
    });

    test('só as chaves do catálogo têm ícone; o resto vira settings', () {
      expect(toolIcon('pencil'), LucideIcons.pencil);
      expect(toolIcon('chart-column'), LucideIcons.chartColumn);
      expect(toolIcon('chave-que-nao-existe'), LucideIcons.settings);
      expect(toolIcon(null), LucideIcons.settings);
      // As 26 chaves da lista do catálogo mais o padrão `settings`.
      expect(toolIconKeys, hasLength(27));
      expect(toolIconKeys, contains('settings'));
    });

    testWidgets('cartão mostra o label e o loading do evento', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ToolCard(
              tool: ToolUse(
                'updateFarm',
                ToolState.running,
                label: 'Edição de fazenda',
                loading: 'Preparando a edição da fazenda…',
                icon: 'pencil',
              ),
            ),
          ),
        ),
      );
      expect(find.text('Edição de fazenda'), findsOneWidget);
      expect(find.text('Preparando a edição da fazenda…'), findsOneWidget);
      expect(find.text('updateFarm'), findsNothing);
    });

    testWidgets('cartão sem label nunca mostra o nome técnico', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ToolCard(tool: ToolUse('updateFarm', ToolState.running)),
          ),
        ),
      );
      expect(find.text('Consulta ao sistema'), findsOneWidget);
      expect(find.text('Consultando…'), findsOneWidget);
      expect(find.textContaining('updateFarm'), findsNothing);
    });

    testWidgets('cartão diz o estado em texto, não só em cor', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ToolCard(
              tool: ToolUse(
                'listFields',
                ToolState.failed,
                label: 'Consulta de talhões',
              ),
            ),
          ),
        ),
      );
      expect(find.text('Consulta de talhões'), findsOneWidget);
      expect(find.text('Falhou'), findsOneWidget);
    });
  });
}
