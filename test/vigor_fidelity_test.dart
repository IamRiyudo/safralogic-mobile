import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_area_map.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_chart.dart';

import 'support/vigor_support.dart';

// Medidas do web (Playwright, 390 px, .superpowers/sdd/mobile-ndvi/medidas-web.json).
// A Surface do app não soma o filete de 1 px da caixa (divergência global registrada):
// a largura útil fica 2 px acima do web (326 contra 324). Aqui se confere o que não
// depende da fonte (o web usa a Geist, o app a Inter): alturas e os vãos entre blocos.
void main() {
  testWidgets('aba Vigor em 390 px bate com as medidas do web', (tester) async {
    await pumpVigor(tester, vigorReply);

    Rect of(Finder f) => tester.getRect(f.first);
    final sentence = of(find.textContaining('Queda de 10%'));
    final comparison = of(find.textContaining('No período anterior'));
    final ndvi = of(find.widgetWithText(FilledButton, 'NDVI'));
    final evi = of(find.widgetWithText(OutlinedButton, 'EVI'));
    final chart = of(find.byType(VigorChart));
    final legendFirst = of(find.text('Atual, Soja 2026'));
    final legendLast = of(find.text('Com nuvem ou sombra, fora da leitura'));
    final map = of(find.byType(VigorMapFrame));
    final creditLink = of(
      find.ancestor(
        of: find.text('© OpenStreetMap'),
        matching: find.byType(InkWell),
      ),
    );
    final source = of(find.text('Fonte'));
    final explanation = of(find.textContaining('O NDVI vai de 0 a 1'));
    final table = of(find.byKey(const ValueKey('vigor-values-table')));

    // Frase: 17/24 w600 e 15/24, cada uma em até duas linhas de 24 (web: 48 e 48).
    expect(sentence.height, 48);
    expect(comparison.height, 48);
    expect(comparison.top, sentence.bottom);
    // Índices: botões de 44 com 8 entre eles (web: 44, gap 8), 16 depois da frase.
    expect(ndvi.height, 44);
    expect(evi.height, 44);
    expect(evi.left - ndvi.right, 8);
    expect(ndvi.top - comparison.bottom, 16);
    // Gráfico: 260 de altura, 16 depois dos botões; legenda 16 depois do gráfico.
    expect(chart.height, 260);
    expect(chart.top - ndvi.bottom, 16);
    expect(legendFirst.top - chart.bottom, 16);
    expect(legendFirst.height, 18);
    // Legenda em duas linhas (18 + 4 + 18) e o mapa 16 abaixo; mapa de 208 no celular.
    expect(legendLast.top - legendFirst.top, 22);
    expect(map.top - legendLast.bottom, 16);
    expect(map.height, 208);
    // Crédito do mapa: 4 abaixo do mapa, alvo de 44.
    expect(creditLink.height, 44);
    expect(creditLink.top - map.bottom, 4);
    // Fatos: a linha de "Fonte" começa 16 abaixo do crédito (8 de vão + 8 de respiro da DetailLine, que o web não tem na 1ª linha).
    expect(source.top - creditLink.bottom, 16);
    // Explicação 13/18 e a tabela recolhida de 46 (44 + o filete de 1 px de cada lado).
    expect(explanation.height % 18, 0);
    expect(table.height, 46);
    expect(table.top - explanation.bottom, 16);
  });
}
