import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/review/review_models.dart';
import 'package:safralogic_mobile/features/soil/review/review_repository.dart';
import 'package:safralogic_mobile/features/soil/review/soil_layer_page.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';
import 'support/soil_review_support.dart';

Finder _input(String code) => find.descendant(of: find.byKey(Key('review-$code')), matching: find.byType(TextField));

Future<SpyBackend> _pump(
  WidgetTester tester, {
  SoilLayer? layer,
  SpyHandler? handler,
  bool multi = false,
  List<SoilLayer>? changed,
}) async {
  final backend = SpyBackend(handler ?? (r) => reviewReply(r));
  await pumpScreen(
    tester,
    SoilLayerPage(
      repository: SoilReviewRepository(dioOn(backend)),
      analysisId: 5,
      layer: layer ?? SoilLayer.fromJson(layerJson()),
      multiSample: multi,
      farmFields: const [(id: 3, name: 'Talhão 3'), (id: 4, name: 'Talhão 4')],
      onChanged: (l) => changed?.add(l),
      onOpenPdf: () {},
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('review-save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mostra título, origem no PDF, seções numeradas e os valores como o laudo imprime', (tester) async {
    await _pump(tester);
    expect(find.text('Camada 0–20 cm'), findsOneWidget);
    expect(find.text('No PDF: Página 1, linha "0-20 cm"'), findsOneWidget);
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

  testWidgets('conferência dos índices, classes do manual e demais resultados vêm do backend', (tester) async {
    final backend = await _pump(tester);
    expect(find.text('saturação por bases (V%)'), findsOneWidget);
    expect(find.text('Não bate'), findsOneWidget);
    expect(find.text('Confere'), findsWidgets);
    expect(find.textContaining('Diferença de 20%'), findsOneWidget);
    expect(find.text('Adequado'), findsOneWidget);
    expect(find.text('3ª de 4 classes'), findsOneWidget);
    expect(find.text('O laudo não traz Sódio (Na).'), findsOneWidget);
    expect(find.text('O que foi assumido'), findsOneWidget);
    expect(find.text('Extrator do P'), findsOneWidget);
    expect(find.text('Mehlich-1'), findsNWidgets(2));
    expect(backend.where('GET', '/soil-analyses/5/layers/10/interpretation'), hasLength(1));
  });

  testWidgets('corrigir um teor envia só ele, com ponto decimal e a unidade, e mostra o resultado', (tester) async {
    final changed = <SoilLayer>[];
    final backend = await _pump(
      tester,
      changed: changed,
      handler: (r) {
        if (r.method == 'PATCH') {
          return FakeReply(200, layerJson(consistency: 'OK')..['calcium'] = 1.5);
        }
        return reviewReply(r);
      },
    );
    await tester.enterText(_input('CALCIUM'), '15,5');
    await tester.pump();
    expect(find.text('1 teor alterado nesta camada.'), findsOneWidget);
    expect(find.text('Salvar correções'), findsOneWidget);
    expect(find.textContaining('Mostra os valores salvos'), findsWidgets);

    await _tapSave(tester);

    final patch = backend.where('PATCH', '/soil-analyses/5/layers/10').single;
    expect(patch.body, {
      'values': {'CALCIUM': '15.5'},
      'units': {'CALCIUM': 'MMOLC_DM3'},
    });
    expect(find.text('Correções salvas. A conferência abaixo já usa os novos valores.'), findsOneWidget);
    expect(changed.single.consistency, CheckStatus.ok);
    // Depois de salvar, as classes são pedidas de novo.
    expect(backend.where('GET', '/soil-analyses/5/layers/10/interpretation'), hasLength(2));
  });

  testWidgets('trocar a unidade pela folha de escolha vai junto no corpo', (tester) async {
    final backend = await _pump(tester, handler: (r) => r.method == 'PATCH' ? FakeReply(200, layerJson()) : reviewReply(r));
    await tester.tap(find.byKey(const Key('review-unit-CALCIUM')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mg/dm³').last);
    await tester.pumpAndSettle();
    await _tapSave(tester);
    final patch = backend.where('PATCH', '/soil-analyses/5/layers/10').single;
    expect(patch.body, {
      'values': {'CALCIUM': '25'},
      'units': {'CALCIUM': 'MG_DM3'},
    });
  });

  testWidgets('confirmar sem mudar manda corpo vazio e diz que a leitura foi confirmada', (tester) async {
    final backend = await _pump(tester, handler: (r) => r.method == 'PATCH' ? FakeReply(200, layerJson()) : reviewReply(r));
    await _tapSave(tester);
    final patch = backend.where('PATCH', '/soil-analyses/5/layers/10').single;
    expect(patch.body, {'values': <String, Object?>{}, 'units': <String, Object?>{}});
    expect(find.text('Leitura confirmada como está.'), findsOneWidget);
  });

  testWidgets('número inválido bloqueia o envio, marca o campo e conta os itens que faltam', (tester) async {
    final backend = await _pump(tester);
    await tester.enterText(_input('CALCIUM'), '1.200,5');
    await tester.enterText(_input('MAGNESIUM'), '-3');
    await tester.pump();
    expect(find.text('Faltam corrigir 2 itens.'), findsOneWidget);
    await _tapSave(tester);
    expect(backend.where('PATCH', '/soil-analyses/5/layers/10'), isEmpty);
    expect(find.text('Corrija os campos marcados antes de salvar.'), findsOneWidget);
    expect(find.text('Use só números, com vírgula para os decimais.'), findsOneWidget);
    expect(find.text('O teor não pode ser negativo.'), findsOneWidget);
  });

  testWidgets('erro do servidor aparece inline com a mensagem dele e as correções ficam', (tester) async {
    await _pump(tester, handler: (r) => r.method == 'PATCH' ? serverError(400, 'Cálcio com mais casas decimais que o campo guarda') : reviewReply(r));
    await tester.enterText(_input('CALCIUM'), '3');
    await tester.pump();
    await _tapSave(tester);
    expect(find.text('Cálcio com mais casas decimais que o campo guarda'), findsOneWidget);
    expect(tester.widget<TextField>(_input('CALCIUM')).controller!.text, '3');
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

    await tester.tap(find.byKey(const Key('review-discard')));
    await tester.pump();
    expect(tester.widget<TextField>(_input('ALUMINUM')).controller!.text, '0,4');
    expect(find.text('Bate com o PDF? Confirme a leitura.'), findsOneWidget);
  });

  testWidgets('valor fora da faixa traz o aviso com a unidade provável', (tester) async {
    await _pump(tester, layer: SoilLayer.fromJson(deepLayerJson()));
    expect(
      find.text('potássio (K) lido como 117 cmolc/dm³, acima do máximo plausível de 3 cmolc/dm³. O laudo pode estar em mg/dm³.'),
      findsOneWidget,
    );
    // Camada de 20 cm em diante não tem adubação.
    expect(find.text('Adubação recomendada'), findsNothing);
    expect(find.text('Este laudo não imprime SB, T, V% nem m%', skipOffstage: false), findsNothing);
  });

  testWidgets('adubação pede a produtividade, envia o pedido e mostra as doses do backend', (tester) async {
    final backend = await _pump(tester);
    await tester.tap(find.byKey(const Key('fert-calculate')));
    await tester.pumpAndSettle();
    expect(find.text('Informe a produtividade esperada, em t/ha.'), findsOneWidget);
    expect(backend.where('POST', '/soil-analyses/5/layers/10/fertilization'), isEmpty);

    await tester.enterText(find.descendant(of: find.byKey(const Key('fert-yield')), matching: find.byType(TextField)), '3,5');
    await tester.tap(find.byKey(const Key('fert-order')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2º cultivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fert-calculate')));
    await tester.pumpAndSettle();

    final post = backend.where('POST', '/soil-analyses/5/layers/10/fertilization').single;
    expect(post.body, {'expectedYield': 3.5, 'croppingOrder': 'SECOND', 'previousCrop': null});
    expect(find.text('80 kg/ha'), findsOneWidget);
    expect(find.text('até 45 kg/ha'), findsOneWidget);
    expect(find.text('Sem dose'), findsOneWidget);
    expect(find.text('A soja fixa o nitrogênio.'), findsOneWidget);
    expect(find.text('Soja, pelo manual: Manual do Cerrado'), findsOneWidget);
  });

  testWidgets('laudo de várias amostras liga a amostra ao talhão e à camada', (tester) async {
    final layer = SoilLayer.fromJson(layerJson(depthFrom: null, depthTo: null, sampleLabel: '122913/19'));
    final changed = <SoilLayer>[];
    final backend = await _pump(
      tester,
      layer: layer,
      multi: true,
      changed: changed,
      handler: (r) => r.method == 'PUT'
          ? FakeReply(200, layerJson(sampleLabel: '122913/19', fieldId: 4, depthFromLink: true))
          : reviewReply(r),
    );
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
    await tester.pumpAndSettle();

    final put = backend.where('PUT', '/soil-analyses/5/layers/10/field').single;
    expect(put.body, {'fieldId': 4, 'depthFromCm': 0, 'depthToCm': 20});
    expect(changed.single.fieldId, 4);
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
    await pumpScreen(
      tester,
      SoilLayerPage(
        repository: SoilReviewRepository(dioOn(SpyBackend((r) => reviewReply(r)))),
        analysisId: 5,
        layer: SoilLayer.fromJson(layerJson()),
        multiSample: false,
        farmFields: const [],
        onChanged: (_) {},
        onOpenPdf: () {},
      ),
      width: 320,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final key in ['review-save', 'open-pdf', 'review-unit-CALCIUM']) {
      expect(tester.getSize(find.byKey(Key(key))).height, greaterThanOrEqualTo(44), reason: key);
    }
  });
}
