import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/review/review_logic.dart';
import 'package:safralogic_mobile/features/soil/review/review_models.dart';

import 'support/soil_review_support.dart';

SoilLayer _layer([Map<String, Object?>? json]) => SoilLayer.fromJson(json ?? layerJson());

ReviewFieldView _view(SoilLayer layer, ReviewField f) => fieldViews(layer).firstWhere((v) => v.field == f);

void main() {
  group('número', () {
    test('rascunho usa vírgula e não deixa ".0"', () {
      expect(draftText(5.0), '5');
      expect(draftText(0.2992), '0,2992');
      expect(draftText(null), '');
    });

    test('exibição com milhar e casas sem zero à direita', () {
      expect(formatReviewNumber(1200.5), '1.200,5');
      expect(formatReviewNumber(0.2992), '0,2992');
      expect(formatReviewNumber(3), '3');
    });
  });

  group('campos da camada', () {
    test('com leitura mostra o número impresso e o equivalente gravado', () {
      final v = _view(_layer(), ReviewField.calcium);
      expect(v.asPrinted, isTrue);
      expect(v.current, const ValueInUnit(25, ReviewUnit.mmolc));
      expect(v.equivalent, 2.5);
      expect(v.initialDraft.text, '25');
    });

    test('sem leitura mostra o gravado na unidade canônica, sem equivalente', () {
      final v = _view(_layer(), ReviewField.magnesium);
      expect(v.asPrinted, isFalse);
      expect(v.current, const ValueInUnit(1.2, ReviewUnit.cmolc));
      expect(v.equivalent, isNull);
    });

    test('campo corrigido guarda o que a IA leu', () {
      final v = _view(_layer(), ReviewField.aluminum);
      expect(v.original, const ValueInUnit(4, ReviewUnit.cmolc));
      expect(v.describe(v.original!), '4 cmolc/dm³');
    });

    test('a unidade da MO é a que o laudo imprime e a do P é mg/dm³', () {
      final layer = _layer();
      expect(_view(layer, ReviewField.organicMatter).canonicalLabel, 'g/dm³');
      expect(_view(layer, ReviewField.phosphorus).canonicalLabel, 'mg/dm³');
      expect(_view(_layer(deepLayerJson()), ReviewField.phosphorus).canonicalLabel, '');
    });

    test('faixa plausível liga ao campo certo e a frase sugere a unidade', () {
      final layer = _layer(deepLayerJson());
      final v = _view(layer, ReviewField.potassium);
      expect(
        describeOutOfRange(v.outOfRange!),
        'potássio (K) lido como 117 cmolc/dm³, acima do máximo plausível de 3 cmolc/dm³. O laudo pode estar em mg/dm³.',
      );
      expect(_view(layer, ReviewField.calcium).outOfRange, isNull);
    });
  });

  group('montagem da revisão', () {
    final views = fieldViews(_layer());

    Map<ReviewField, Draft> drafts() => {for (final v in views) v.field: v.initialDraft};

    test('sem mudança o corpo é vazio (confirma a leitura)', () {
      final body = buildReviewBody(views, drafts());
      expect(body.valid, isTrue);
      expect(body.values, isEmpty);
      expect(body.units, isEmpty);
    });

    test('envia só o campo alterado, com ponto decimal e a unidade escolhida', () {
      final d = drafts();
      d[ReviewField.calcium] = const Draft('1,5', ReviewUnit.mmolc);
      final body = buildReviewBody(views, d);
      expect(body.values, {ReviewField.calcium: '1.5'});
      expect(body.units, {ReviewField.calcium: ReviewUnit.mmolc});
    });

    test('trocar só a unidade conta como mudança', () {
      final d = drafts();
      d[ReviewField.calcium] = const Draft('25', ReviewUnit.mgDm3);
      final body = buildReviewBody(views, d);
      expect(body.values, {ReviewField.calcium: '25'});
      expect(body.units[ReviewField.calcium], ReviewUnit.mgDm3);
    });

    test('"5,20" é o mesmo número de 5,2: escala não é mudança', () {
      final d = drafts();
      d[ReviewField.phWater] = const Draft('5,40', null);
      expect(buildReviewBody(views, d).values, isEmpty);
    });

    test('em branco apaga o teor e não manda unidade', () {
      final d = drafts();
      d[ReviewField.magnesium] = const Draft('', ReviewUnit.cmolc);
      final body = buildReviewBody(views, d);
      expect(body.values, {ReviewField.magnesium: null});
      expect(body.units, isEmpty);
    });

    test('texto inválido e negativo viram erro por campo e nada vai', () {
      final d = drafts();
      d[ReviewField.calcium] = const Draft('1.200,5', ReviewUnit.cmolc);
      d[ReviewField.magnesium] = const Draft('-1', ReviewUnit.cmolc);
      final body = buildReviewBody(views, d);
      expect(body.valid, isFalse);
      expect(body.errors[ReviewField.calcium], 'Use só números, com vírgula para os decimais.');
      expect(body.errors[ReviewField.magnesium], 'O teor não pode ser negativo.');
    });
  });

  group('nomes e situação', () {
    test('rótulos por profundidade, por amostra e por ordem da linha', () {
      expect(layerLabel(_layer()), '0–20 cm');
      expect(layerTitle(_layer()), 'Camada 0–20 cm');
      final sample = _layer(layerJson(depthFrom: null, depthTo: null, sampleLabel: '122913/19'));
      expect(layerTitle(sample), 'Amostra 122913/19');
      final linked = _layer(layerJson(sampleLabel: '122913/19', depthFromLink: true));
      expect(layerLabel(linked), '122913/19, 0–20 cm');
      expect(layerLabel(_layer(layerJson(depthFrom: null, depthTo: null, rowIndex: 2))), 'Linha 3');
    });

    test('origem no PDF', () {
      expect(layerOrigin(_layer()), 'Página 1, linha "0-20 cm"');
      expect(layerOrigin(_layer(deepLayerJson())), isNull);
    });

    test('laudo de várias amostras é o que tem linha sem profundidade', () {
      final byDepth = [_layer(), _layer(deepLayerJson())];
      final bySample = [
        _layer(layerJson(depthFrom: null, depthTo: null, sampleLabel: 'A')),
        _layer(layerJson(id: 12, depthFrom: null, depthTo: null, sampleLabel: 'B')),
      ];
      expect(isMultiSample(byDepth), isFalse);
      expect(isMultiSample(bySample), isTrue);
      expect(isMultiSample([bySample.first]), isFalse);
    });

    test('situação vem da conferência do backend', () {
      expect(layerSituation(_layer()), LayerSituation.attention);
      expect(layerSituation(_layer(deepLayerJson())), LayerSituation.attention);
      expect(layerSituation(_layer(layerJson(consistency: 'OK'))), LayerSituation.matches);
      expect(layerSituation(_layer(layerJson(consistency: 'NOT_POSSIBLE'))), LayerSituation.unchecked);
    });
  });

  test('dose: número, faixa, "até" e sem dose', () {
    FertilizationDose d(num? min, num? max) =>
        FertilizationDose(nutrientLabel: 'x', stage: 'y', minimum: min?.toDouble(), maximum: max?.toDouble());
    expect(doseText(d(80, 80)), '80 kg/ha');
    expect(doseText(d(10, 20)), '10 a 20 kg/ha');
    expect(doseText(d(0, 45)), 'até 45 kg/ha');
    expect(doseText(d(null, null)), 'Sem dose');
  });
}
