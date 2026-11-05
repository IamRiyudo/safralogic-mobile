import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/field_crop.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/simple_enums.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/soil_region.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/units.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/fertilization_models.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/interpretation_models.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/fertilization_recommender.dart';

/// Oráculo da adubação: as tabelas e os exemplos dos manuais, lidos na página,
/// portados do `FertilizationRecommenderTest` do backend. O principal é o
/// exemplo do N do milho do livro do Cerrado (Sousa & Lobato, 2004, p. 143): 80 kg/ha.
JavaDecimal d(String s) => JavaDecimal.parse(s);

SoilInterpretation classes(int? phosphorus, int? potassium) => SoilInterpretation(SoilRegion.undefined, 'manual', [
  _classOf(InterpretedAttribute.phosphorus, phosphorus),
  _classOf(InterpretedAttribute.potassium, potassium),
]);

AttributeInterpretation _classOf(InterpretedAttribute attribute, int? position) => position == null
    ? AttributeInterpretation.notAvailable(attribute, null, InterpretationUnit.mgDm3, 'Sem extrator.')
    : AttributeInterpretation(
        attribute,
        InterpretationStatus.available,
        d('10'),
        InterpretationUnit.mgDm3,
        'classe',
        position,
        const ['a', 'b', 'c', 'd', 'e'],
        'fonte',
        const [],
        null,
      );

void main() {
  const recommender = FertilizationRecommender();

  FertilizationRecommendation recommend(
    SoilRegion region,
    FieldCrop? crop,
    String yield,
    int? p,
    int? k, {
    String? clay,
    String? cec,
    String? organicMatter,
    CroppingOrder? order,
    PreviousCrop? previous,
    List<CropHistoryEntry> history = const [],
  }) {
    return recommender.recommend(
      FertilizationRequest(
        region: region,
        crop: crop,
        expectedYield: d(yield),
        interpretation: classes(p, k),
        clayPercent: clay == null ? null : d(clay),
        totalCec: cec == null ? null : d(cec),
        organicMatterPercent: organicMatter == null ? null : d(organicMatter),
        croppingOrder: order,
        previousCrop: previous,
        cropHistory: history,
      ),
    );
  }

  List<NutrientDose> doses(FertilizationRecommendation r, Nutrient n) => r.doses.where((x) => x.nutrient == n).toList();
  String single(FertilizationRecommendation r, Nutrient n) {
    final found = doses(r, n);
    expect(found, hasLength(1));
    return found.first.minimum!.stripTrailingZeros().toPlainString();
  }

  test('Cerrado: N do milho do exemplo do livro (p. 143): 10 t/ha, MO 3 %, histórico de 3 cultivos -> 79,8 = 80', () {
    final r = recommend(
      SoilRegion.cerrado,
      FieldCrop.corn,
      '10',
      4,
      3,
      clay: '42',
      cec: '8',
      organicMatter: '3',
      history: [
        CropHistoryEntry(PreviousCrop.legume, d('60'), 3),
        CropHistoryEntry(PreviousCrop.grass, d('140'), 2),
        CropHistoryEntry(PreviousCrop.legume, d('65'), 1),
      ],
    );
    expect(single(r, Nutrient.n), '80');
  });

  test(
    'Cerrado: soja com P baixo e argila 42 %: corretiva 100 (Tabela 8) + manutenção 60; K médio e CTC 8,7: 50 + 60',
    () {
      final r = recommend(
        SoilRegion.cerrado,
        FieldCrop.soybean,
        '3',
        2,
        2,
        clay: '42',
        cec: '8.7',
        organicMatter: '2.4',
      );
      expect(doses(r, Nutrient.p2o5).map((x) => x.minimum!.toString()), ['100', '60']);
      expect(doses(r, Nutrient.k2o).map((x) => x.minimum!.toString()), ['50', '60']);
      expect(r.assumptions.any((a) => a.contains('sequeiro')), isTrue);
    },
  );

  test(
    'RS e SC 6.1.18: soja, 1º cultivo, P baixo (95) e K baixo (115), 4 t/ha: +15 de P e +25 de K por t acima de 3',
    () {
      final r = recommend(SoilRegion.south, FieldCrop.soybean, '4', 2, 2, order: CroppingOrder.first);
      expect(single(r, Nutrient.p2o5), '110');
      expect(single(r, Nutrient.k2o), '140');
    },
  );

  test('RS e SC: teor muito alto não recebe nada no 1º cultivo e vai "até 45" no 2º', () {
    final first = recommend(SoilRegion.south, FieldCrop.soybean, '3', 5, 5, order: CroppingOrder.first);
    final second = recommend(SoilRegion.south, FieldCrop.soybean, '3', 5, 5, order: CroppingOrder.second);
    expect(single(first, Nutrient.p2o5), '0');
    final upTo = doses(second, Nutrient.p2o5).first;
    expect(upTo.minimum!.signum, 0);
    expect(upTo.maximum!.toString(), '45');
  });

  test('RS e SC 6.1.14: N do milho com MO 2 % e gramínea = 90; 8 t/ha soma 2 x 15 = 120; P 130 + 30 = 160', () {
    final r = recommend(
      SoilRegion.south,
      FieldCrop.corn,
      '8',
      3,
      3,
      organicMatter: '2',
      order: CroppingOrder.first,
      previous: PreviousCrop.grass,
    );
    expect(single(r, Nutrient.n), '120');
    expect(single(r, Nutrient.p2o5), '160');
  });

  test('RS e SC: o N do milho exige a cultura antecedente', () {
    final r = recommend(SoilRegion.south, FieldCrop.corn, '6', 3, 3, organicMatter: '2');
    final n = doses(r, Nutrient.n).first;
    expect(n.minimum, isNull);
    expect(n.reason, contains('antecedente'));
  });

  test('MG 18.4.13.1: milho de 6-8 t/ha, P médio 80, K bom 40, N de cobertura 100 - 20 (após soja) = 80', () {
    final r = recommend(SoilRegion.minasGerais, FieldCrop.corn, '7', 3, 4, previous: PreviousCrop.legume);
    expect(single(r, Nutrient.p2o5), '80');
    expect(single(r, Nutrient.k2o), '40');
    final cover = doses(r, Nutrient.n).firstWhere((x) => x.stage == 'Cobertura');
    expect(cover.minimum!.toString(), '80');
  });

  test('MG: classe muito baixa vale 1,25 x a baixa (150); muito boa só reposição', () {
    final r = recommend(SoilRegion.minasGerais, FieldCrop.soybean, '3', 1, 5);
    expect(single(r, Nutrient.p2o5), '150');
    expect(doses(r, Nutrient.k2o).first.reason, contains('reposição'));
  });

  test('SP 19.12: soja de 3,0-3,4 t/ha, P resina baixo 70, K médio 50, S 15 x 3,2 = 48', () {
    final r = recommend(SoilRegion.saoPaulo, FieldCrop.soybean, '3.2', 2, 3);
    expect(single(r, Nutrient.p2o5), '70');
    expect(single(r, Nutrient.k2o), '50');
    expect(single(r, Nutrient.s), '48');
  });

  test('SP 13.7: milho de 6-8 t/ha, P muito baixo 90; K alto 30 no plantio e 0 em cobertura; sem N', () {
    final r = recommend(SoilRegion.saoPaulo, FieldCrop.corn, '7', 1, 4);
    expect(single(r, Nutrient.p2o5), '90');
    expect(doses(r, Nutrient.k2o).map((x) => x.minimum!.toString()), ['30', '0']);
    expect(doses(r, Nutrient.n).first.reason, contains('divergem'));
  });

  test('P sem classe diz por quê; só soja e milho têm adubação', () {
    final r = recommend(SoilRegion.south, FieldCrop.soybean, '3', null, 2, order: CroppingOrder.first);
    expect(doses(r, Nutrient.p2o5).first.reason, allOf(contains('Sem classe de P'), contains('Sem extrator')));
    final coffee = recommend(SoilRegion.cerrado, FieldCrop.coffee, '3', 2, 2);
    expect(coffee.doses.single.reason, contains('soja e milho'));
  });
}
