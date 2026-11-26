import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/review/review_models.dart';
import 'package:safralogic_mobile/features/soil/review/soil_layer_page.dart';

import 'support/laudos_support.dart';
import 'support/onda4_support.dart';
import 'support/soil_review_support.dart';

Finder _input(String code) => find.descendant(of: find.byKey(Key('review-$code')), matching: find.byType(TextField));

Future<Laudos> _pump(
  WidgetTester tester, {
  Map<String, Object?>? layer,
  SpyHandler? handler,
  bool multi = false,
  List<SoilLayer>? changed,
  double width = 390,
}) async {
  final laudos = (await tester.runAsync(() => Laudos.open(handler: handler)))!;
  addTearDown(() => tester.runAsync(laudos.close));
  final json = layer ?? layerJson();
  await tester.runAsync(() async {
    await laudos.seed('soil-analyses', analysisJson(), parentEntity: 'fields', parentId: 3);
    await laudos.seedLayer(json);
    await laudos.seed('fields', {'id': 4, 'farmId': 1, 'identification': 'Talhão 4'}, parentEntity: 'farms', parentId: 1);
  });
  await pumpScreen(
    tester,
    SoilLayerPage(
      repository: laudos.review,
      analysisId: 5,
      layer: SoilLayer.fromJson(json),
      multiSample: multi,
      farmFields: const [(id: 3, name: 'Talhão 3'), (id: 4, name: 'Talhão 4')],
      onChanged: (l) => changed?.add(l),
      onOpenPdf: () {},
    ),
    width: width,
    height: 9000,
  );
  await settleDb(tester);
  return laudos;
}

Future<List<Map<String, dynamic>>> _queued(WidgetTester tester, Laudos laudos) async => [
  for (final e in (await tester.runAsync(laudos.local.outbox))!) jsonDecode(e.payloadJson) as Map<String, dynamic>,
];

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('review-save')));
  await settleDb(tester);
}

void main() {
  testWidgets('mostra título, origem no PDF, seções numeradas e os valores como o laudo imprime', (tester) async {
    await _pump(tester);
    expect(find.text('Camada 0–20 cm'), findsOneWidget);
    expect(find.text('No PDF'), findsOneWidget);
    expect(find.text('Página 1, linha "0-20 cm"'), findsOneWidget);
    expect(find.text('Complexo de troca'), findsOneWidget);
    expect(find.text('Demais teores'), findsOneWidget);
    // Cálcio como impresso (25 mmolc/dm³), com o equivalente gravado logo abaixo.
    expect(tester.widget<TextField>(_input('CALCIUM')).controller!.text, '25');
    expect(find.text('Entra no cálculo como 2,5 cmolc/dm³.'), findsOneWidget);
    // K gravado na unidade canônica, com vírgula decimal.
    expect(tester.widget<TextField>(_input('POTASSIUM')).controller!.text, '0,2992');
    expect(find.text('Bate com o PDF? Confirme a leitura.'), findsOneWidget);
    expect(find.text('Confirmar leitura'), findsOneWidget);
  });

  testWidgets('teor que o laudo não trouxe fica recolhido e lista as siglas', (tester) async {
    await _pump(tester);
    expect(find.text('2 teores que a leitura não trouxe'), findsOneWidget);
    expect(find.text('Na, SMP'), findsOneWidget);
  });

  testWidgets('conferência dos índices vem do laudo e as classes do manual saem do aparelho, sem rede', (tester) async {
    final laudos = await _pump(tester);
    expect(find.text('saturação por bases (V%)'), findsOneWidget);
    expect(find.text('Não bate'), findsOneWidget);
    expect(find.text('Confere'), findsWidgets);
    expect(find.textContaining('Diferença de 20%'), findsOneWidget);
    // Classes do manual do Cerrado, calculadas aqui.
    expect(find.text('Adequado'), findsWidgets);
    expect(find.text('Alto'), findsWidgets);
    expect(find.text('Extrator do P'), findsOneWidget);
    expect(find.textContaining('K convertido de 0,2992 cmolc/dm³ para mg/dm³'), findsOneWidget);
    expect(laudos.backend.requests, isEmpty);
  });

  testWidgets('corrigir um teor grava no aparelho só ele, com ponto decimal e a unidade, e sobe pela fila', (tester) async {
    final changed = <SoilLayer>[];
    final laudos = await _pump(tester, changed: changed);
    await tester.enterText(_input('CALCIUM'), '15,5');
    await tester.pump();
    expect(find.text('1 teor alterado nesta camada.'), findsOneWidget);
    expect(find.text('Salvar correções'), findsOneWidget);
    expect(find.textContaining('Mostra os valores salvos'), findsWidgets);

    await _tapSave(tester);

    final patch = (await _queued(tester, laudos)).single;
    expect(patch['method'], 'PATCH');
    expect(patch['path'], '/soil-analyses/5/layers/10');
    expect(patch['body'], {
      'values': {'CALCIUM': '15.5'},
      'units': {'CALCIUM': 'MMOLC_DM3'},
    });
    expect(find.text('Correções guardadas no aparelho. A conferência dos índices é refeita quando elas subirem.'), findsOneWidget);
    expect(changed.single.values[ReviewField.calcium], 1.55);
    expect(changed.single.readings[ReviewField.calcium], const ValueInUnit(15.5, ReviewUnit.mmolc));
  });

  testWidgets('trocar a unidade pela folha de escolha vai junto no corpo', (tester) async {
    final laudos = await _pump(tester);
    await tester.tap(find.byKey(const Key('review-unit-CALCIUM')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mg/dm³').last);
    await tester.pumpAndSettle();
    await _tapSave(tester);
    final patch = (await _queued(tester, laudos)).single;
    expect(patch['body'], {
      'values': {'CALCIUM': '25'},
      'units': {'CALCIUM': 'MG_DM3'},
    });
  });

  testWidgets('confirmar sem mudar manda corpo vazio e diz que a leitura foi confirmada', (tester) async {
    final laudos = await _pump(tester);
    await _tapSave(tester);
    final patch = (await _queued(tester, laudos)).single;
    expect(patch['body'], {'values': <String, Object?>{}, 'units': <String, Object?>{}});
    expect(find.text('Leitura confirmada como está.'), findsOneWidget);
  });

  testWidgets('número inválido bloqueia o envio, marca o campo e conta os itens que faltam', (tester) async {
    final laudos = await _pump(tester);
    await tester.enterText(_input('CALCIUM'), '1.200,5');
    await tester.enterText(_input('MAGNESIUM'), '-3');
    await tester.pump();
    expect(find.text('Faltam corrigir 2 itens.'), findsOneWidget);
    await _tapSave(tester);
    expect(await tester.runAsync(laudos.local.outbox), isEmpty);
    expect(find.text('Corrija os campos marcados antes de salvar.'), findsOneWidget);
    expect(find.text('Use só números, com vírgula para os decimais.'), findsOneWidget);
    expect(find.text('O teor não pode ser negativo.'), findsOneWidget);
  });

  testWidgets('valor que a coluna não guarda é recusado no aparelho, com a mensagem e a correção na tela', (tester) async {
    final laudos = await _pump(tester);
    await tester.enterText(_input('PH_WATER'), '5,456');
    await tester.pump();
    await _tapSave(tester);
    expect(find.text('Informe pH em água com no máximo 2 casas decimais.'), findsOneWidget);
    expect(tester.widget<TextField>(_input('PH_WATER')).controller!.text, '5,456');
    expect(await tester.runAsync(laudos.local.outbox), isEmpty);
  });

  testWidgets('"Voltar ao lido" restaura o que a IA tinha lido e "Descartar" volta ao gravado', (tester) async {
    await _pump(tester);
    expect(find.text('Corrigido por você.'), findsOneWidget);
    expect(find.textContaining('A IA tinha lido 4 cmolc/dm³', findRichText: true), findsOneWidget);
    await tester.enterText(_input('ALUMINUM'), '9');
    await tester.pump();
    expect(find.text('Corrigido por você.'), findsNothing);
    await tester.enterText(_input('ALUMINUM'), '0,4');
    await tester.pump();
    await tester.tap(find.byKey(const Key('review-restore-ALUMINUM')));
    await tester.pump();
    expect(tester.widget<TextField>(_input('ALUMINUM')).controller!.text, '4');
    expect(find.text('Alterado. Ao salvar, o sistema converte e confere de novo.'), findsOneWidget);

    expect(
      tester.getSize(find.byKey(const Key('review-discard'))).width,
      tester.getSize(find.byKey(const Key('review-save'))).width,
      reason: 'Descartar e Salvar com a mesma largura (antipadrão 27)',
    );
    await tester.tap(find.byKey(const Key('review-discard')));
    await tester.pump();
    expect(tester.widget<TextField>(_input('ALUMINUM')).controller!.text, '0,4');
    expect(find.text('Bate com o PDF? Confirme a leitura.'), findsOneWidget);
  });

  testWidgets('valor fora da faixa traz o aviso com a unidade provável', (tester) async {
    await _pump(tester, layer: deepLayerJson());
    expect(
      find.text('potássio (K) lido como 117 cmolc/dm³, acima do máximo plausível de 3 cmolc/dm³. O laudo pode estar em mg/dm³.'),
      findsOneWidget,
    );
    // Camada de 20 cm em diante não tem adubação.
    expect(find.text('Adubação recomendada'), findsNothing);
    expect(find.text('Este laudo não imprime SB, T, V% nem m%', skipOffstage: false), findsNothing);
  });

  testWidgets('adubação confere a faixa de 0,1 a 30 t/ha no campo e mostra as doses calculadas no aparelho', (tester) async {
    final laudos = await _pump(tester);
    final productivity = find.descendant(of: find.byKey(const Key('fert-yield')), matching: find.byType(TextField));
    await tester.tap(find.byKey(const Key('fert-calculate')));
    await tester.pumpAndSettle();
    expect(find.text('Informe a produtividade esperada, em t/ha.'), findsOneWidget);

    for (final bad in ['0', '0,05', '31', '300']) {
      await tester.enterText(productivity, bad);
      await tester.tap(find.byKey(const Key('fert-calculate')));
      await tester.pumpAndSettle();
      expect(find.text('A produtividade esperada deve ficar entre 0,1 e 30 t/ha.'), findsOneWidget, reason: bad);
      expect(find.text('Soja, pelo manual', skipOffstage: false, findRichText: true), findsNothing);
    }

    await tester.enterText(productivity, '3,5');
    await tester.tap(find.byKey(const Key('fert-order')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2º cultivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fert-calculate')));
    await settleDb(tester);

    expect(find.textContaining('Soja, pelo manual: Cerrado'), findsOneWidget);
    expect(find.text('35 kg/ha'), findsOneWidget); // K₂O de manutenção
    expect(find.text('70 kg/ha'), findsOneWidget); // P₂O₅ de manutenção
    expect(find.textContaining('inoculação'), findsOneWidget);
    expect(laudos.backend.requests, isEmpty);
    expect(await tester.runAsync(laudos.local.outbox), isEmpty);
  });

  testWidgets('laudo de várias amostras liga a amostra ao talhão e à camada', (tester) async {
    final layer = layerJson(depthFrom: null, depthTo: null, sampleLabel: '122913/19');
    final changed = <SoilLayer>[];
    final laudos = await _pump(tester, layer: layer, multi: true, changed: changed);
    expect(find.text('De qual talhão é esta amostra?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('link-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Talhão 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('link-depth')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0 a 20 cm'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('link-save')));
    await settleDb(tester);

    final put = (await _queued(tester, laudos)).single;
    expect(put['method'], 'PUT');
    expect(put['path'], '/soil-analyses/5/layers/10/field');
    expect(put['body'], {'fieldId': 4, 'depthFromCm': 0, 'depthToCm': 20});
    expect(changed.single.fieldId, 4);
    expect(changed.single.depthFromLink, isTrue);
  });

  testWidgets('sair com teor alterado pede confirmação antes de descartar', (tester) async {
    await _pump(tester);
    await tester.enterText(_input('CALCIUM'), '3');
    await tester.pump();
    await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Descartar as alterações?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Camada 0–20 cm'), findsOneWidget);
  });

  testWidgets('em 320 px nada estoura e os alvos de toque têm 44 px', (tester) async {
    await _pump(tester, width: 320);
    expect(tester.takeException(), isNull);
    for (final key in ['review-save', 'open-pdf', 'review-unit-CALCIUM']) {
      expect(tester.getSize(find.byKey(Key(key))).height, greaterThanOrEqualTo(44), reason: key);
    }
  });
}
