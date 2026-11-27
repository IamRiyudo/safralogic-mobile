import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_chart.dart';

import 'support/fake_backend.dart';
import 'support/text_fit.dart';
import 'support/vigor_support.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    group('largura ${width.toInt()}', () {
      testWidgets(
        'pronta: frase, índices, gráfico, legenda, mapa, fatos e tabela, sem estouro',
        (tester) async {
          final p = await pumpVigor(tester, vigorReply, width: width);
          expect(
            find.text('Queda de 10% nas últimas 2 imagens, de 0,72 para 0,65'),
            findsOneWidget,
          );
          expect(
            find.text(
              'No período anterior, nesta mesma época, estava em 0,70 (14% abaixo)',
            ),
            findsOneWidget,
          );
          expect(find.byType(VigorChart), findsOneWidget);
          expect(find.text('Atual, Soja 2026'), findsOneWidget);
          expect(find.text('Anterior, Soja 2025'), findsOneWidget);
          expect(
            find.text('Com nuvem ou sombra, fora da leitura'),
            findsOneWidget,
          );
          expect(find.text('Fonte'), findsOneWidget);
          expect(
            find.text(
              'Sentinel-2 L2A, média de 25 pixels de 10 m num quadrado de 50 m em volta do ponto',
            ),
            findsOneWidget,
          );
          expect(find.text('8 no período, 7 sem nuvem'), findsOneWidget);
          expect(find.text('29/11/2026, NDVI 0,60'), findsOneWidget);
          expect(find.textContaining('O NDVI vai de 0 a 1'), findsOneWidget);
          expect(find.text('Ver os valores em tabela'), findsOneWidget);
          expect(
            p.backend.requests.map(
              (r) => '${r.query['from']}..${r.query['to']}',
            ),
            containsAll(['2026-09-20..2026-11-27', '2025-09-20..2026-03-10']),
          );
          expect(tester.takeException(), isNull);
          expect(brokenWords(tester), isEmpty);
        },
      );

      testWidgets(
        'alvos de toque de 44 px: índices, editar ponto, link do mapa e a tabela',
        (tester) async {
          await pumpVigor(tester, vigorReply, width: width);
          for (final finder in [
            find.widgetWithText(FilledButton, 'NDVI'),
            find.widgetWithText(OutlinedButton, 'EVI'),
            find.widgetWithText(OutlinedButton, 'Editar ponto do talhão'),
            find.ancestor(
              of: find.text('© OpenStreetMap'),
              matching: find.byType(InkWell),
            ),
            find.ancestor(
              of: find.text('Ver os valores em tabela'),
              matching: find.byType(InkWell),
            ),
          ]) {
            expect(
              tester.getSize(finder.first).height,
              greaterThanOrEqualTo(44),
            );
          }
        },
      );

      testWidgets(
        'EVI troca o valor da frase; a tabela mostra os mesmos números',
        (tester) async {
          await pumpVigor(tester, vigorReply, width: width);
          await tester.tap(find.widgetWithText(OutlinedButton, 'EVI'));
          await tester.pump();
          expect(
            find.textContaining('nas últimas 2 imagens, de 0,5'),
            findsOneWidget,
          );
          expect(find.textContaining('para 0,45'), findsOneWidget);
          expect(find.text('29/11/2026, EVI 0,42'), findsOneWidget);

          await tester.tap(find.text('Ver os valores em tabela'));
          await tester.pump();
          expect(find.text('Situação'), findsOneWidget);
          expect(find.text('Nuvem ou sombra'), findsOneWidget);
          expect(find.text('20/09/2026'), findsWidgets);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('o link do mapa abre os termos do OpenStreetMap', (
        tester,
      ) async {
        final p = await pumpVigor(tester, vigorReply, width: width);
        await tester.tap(find.text('© OpenStreetMap'));
        expect(p.opened, ['https://www.openstreetmap.org/copyright']);
      });

      testWidgets('Editar ponto do talhão abre a marcação', (tester) async {
        final p = await pumpVigor(tester, vigorReply, width: width);
        await tester.tap(find.text('Editar ponto do talhão'));
        expect(p.editTaps, hasLength(1));
      });

      testWidgets('sem ponto: pede para marcar e nem pergunta ao servidor', (
        tester,
      ) async {
        final p = await pumpVigor(
          tester,
          vigorReply,
          width: width,
          field: vigorFieldWithoutPoint,
        );
        expect(find.text('Marque o ponto do talhão no mapa'), findsOneWidget);
        expect(
          find.textContaining('lido no ponto que você marcar'),
          findsOneWidget,
        );
        final button = find.widgetWithText(
          FilledButton,
          'Marcar ponto no mapa',
        );
        expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
        await tester.tap(button);
        expect(p.editTaps, hasLength(1));
        expect(p.backend.requests, isEmpty);
      });

      testWidgets(
        'lendo as primeiras imagens: escreve quantas já foram lidas, nunca "sem imagem"',
        (tester) async {
          await pumpVigor(
            tester,
            (r) => FakeReply(
              200,
              vigorBody(
                current: vigorPeriod(
                  'S',
                  '2026-09-20',
                  [],
                  partial: true,
                  scenesRead: 3,
                  scenesTotal: 12,
                ),
              ),
            ),
            width: width,
            pollInterval: const Duration(hours: 1),
          );
          expect(
            find.text('Lendo as imagens do satélite: 3 de 12.'),
            findsOneWidget,
          );
          expect(find.textContaining('Nenhuma imagem'), findsNothing);
        },
      );

      testWidgets(
        'parcial com imagens mostra o gráfico e avisa que completa sozinho',
        (tester) async {
          await pumpVigor(
            tester,
            (r) => FakeReply(
              200,
              vigorBody(
                current: vigorPeriod(
                  'S',
                  '2026-09-20',
                  vigorImages('2026-09-20', [0.2, 0.5, 0.7]),
                  partial: true,
                  scenesRead: 3,
                  scenesTotal: 12,
                ),
              ),
            ),
            width: width,
            pollInterval: const Duration(hours: 1),
          );
          expect(find.byType(VigorChart), findsOneWidget);
          expect(
            find.text(
              'Lendo as imagens do satélite: 3 de 12. O gráfico completa sozinho.',
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets('sem sinal: Sem conexão e Tentar de novo de 44 px', (
        tester,
      ) async {
        await pumpVigor(
          tester,
          (r) => throw StateError('offline'),
          width: width,
        );
        expect(find.text('Sem conexão'), findsOneWidget);
        final retry = find.widgetWithText(OutlinedButton, 'Tentar de novo');
        expect(tester.getSize(retry).height, greaterThanOrEqualTo(44));
        expect(find.byType(VigorChart), findsNothing);
      });

      testWidgets(
        'erro do servidor, satélite fora, desligado e sem imagem têm texto e saída',
        (tester) async {
          await pumpVigor(
            tester,
            (r) => FakeReply(500, {'message': 'x'}),
            width: width,
          );
          expect(
            find.text('Não deu para carregar o vigor da lavoura'),
            findsOneWidget,
          );

          await pumpVigor(
            tester,
            (r) => FakeReply(200, vigorBody(availability: 'UNAVAILABLE')),
            width: width,
          );
          expect(find.text('O satélite não respondeu agora'), findsOneWidget);
          expect(
            find.widgetWithText(OutlinedButton, 'Tentar de novo'),
            findsOneWidget,
          );

          await pumpVigor(
            tester,
            (r) => FakeReply(200, vigorBody(availability: 'DISABLED')),
            width: width,
          );
          expect(
            find.text('O vigor da lavoura está desligado'),
            findsOneWidget,
          );
          expect(find.textContaining('Peça ao administrador'), findsOneWidget);

          await pumpVigor(
            tester,
            (r) => FakeReply(
              200,
              vigorBody(current: vigorPeriod('S', '2026-09-20', [])),
            ),
            width: width,
          );
          expect(
            find.text('Nenhuma imagem de satélite neste período'),
            findsOneWidget,
          );
          expect(
            find.textContaining('entre 20/09/2026 e 27/11/2026'),
            findsOneWidget,
          );
        },
      );

      testWidgets('o servidor diz que não há ponto: pede para marcar', (
        tester,
      ) async {
        await pumpVigor(
          tester,
          (r) => FakeReply(200, vigorBody(availability: 'NO_LOCATION')),
          width: width,
        );
        expect(find.text('Marque o ponto do talhão no mapa'), findsOneWidget);
      });

      testWidgets('desistiu de completar: avisa e oferece Tentar de novo', (
        tester,
      ) async {
        await pumpVigor(
          tester,
          (r) => FakeReply(
            200,
            vigorBody(
              current: vigorPeriod(
                'S',
                '2026-09-20',
                [],
                partial: true,
                scenesRead: 3,
                scenesTotal: 12,
              ),
            ),
          ),
          width: width,
          pollInterval: const Duration(milliseconds: 1),
        );
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(
          find.text('Algumas imagens não puderam ser lidas'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(OutlinedButton, 'Tentar de novo'),
          findsOneWidget,
        );
      });
    });
  }
}
