import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/cation_balance.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/saturation_classes.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/simple_enums.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/units.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/soil_sample.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/cation_balance_calculator.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/soil_fertility_indices_calculator.dart';

/// Oráculo das fórmulas: os exemplos numéricos das fontes, portados dos testes
/// do backend (`SoilFertilityIndicesCalculatorTest`, `CationBalanceCalculatorTest`).
/// Os valores esperados vêm do manual, nunca da implementação.
JavaDecimal d(String s) => JavaDecimal.parse(s);

SoilSample sample(
  String ca,
  String mg,
  String k,
  String? na,
  String? al,
  String hAl, [
  CationUnit unit = CationUnit.cmolcDm3,
]) => SoilSample(d(ca), d(mg), d(k), na == null ? null : d(na), al == null ? null : d(al), d(hAl), unit);

void main() {
  const indices = SoilFertilityIndicesCalculator();
  const balance = CationBalanceCalculator();

  group('Embrapa Solos, Manual de Métodos de Análise de Solo, 3. ed., 2017, cap. 6', () {
    test('SB 3; t 3,4; T 7; V = 100 x 3 / 7 = 42,857 -> 42,9; m = 100 x 0,4 / 3,4 = 11,764 -> 11,8', () {
      final r = indices.calculate(sample('2.0', '0.8', '0.2', null, '0.4', '4.0'));
      expect(r.sumOfBases.toString(), '3.00');
      expect(r.effectiveCec.toString(), '3.40');
      expect(r.totalCec.toString(), '7.00');
      expect(r.baseSaturation.toString(), '42.9');
      expect(r.aluminumSaturation.toString(), '11.8');
      expect(r.aluminumSaturationClass, AluminumSaturationClass.medium);
    });

    test('laudo em mmolc: converte e mostra a fita ("0,7092 -> 0,7" na PST)', () {
      final r = indices.calculate(sample('20', '8', '2', '0.5', '4', '40', CationUnit.mmolcDm3));
      expect(r.steps[0].label, 'Teores em cmolc/dm³');
      expect(r.steps[0].substitution, 'Ca 20 → 2; Mg 8 → 0,8; K 2 → 0,2; Na 0,5 → 0,05; Al 4 → 0,4; H+Al 40 → 4');
      expect(r.steps[1].substitution, '2 + 0,8 + 0,2 + 0,05 = 3,05');
      expect(r.steps.last.substitution, '100 × 0,05 / 7,05 = 0,7092 → 0,7');
    });

    test('PST = 100 x 0,5 / 7,5 = 6,66 -> 6,7 (Doc. 206, Embrapa, 2015): atenção', () {
      final r = indices.calculate(sample('2.0', '0.8', '0.2', '0.5', '0.4', '4.0'));
      expect(r.sodiumSaturation.toString(), '6.7');
      expect(r.sodiumSaturationClass, SodiumSaturationClass.attention);
    });

    test('PST de 15% é sódico (limite inclusivo da Tabela 2 do Doc. 206)', () {
      final r = indices.calculate(sample('2.0', '0.8', '0.2', '1.5', null, '5.5'));
      expect(r.sodiumSaturationClass, SodiumSaturationClass.sodic);
    });

    test('sem Al trocável (padrão IAC/SP): CTC efetiva e m% ficam nulos', () {
      final r = indices.calculate(sample('2.0', '0.8', '0.2', null, null, '4.0'));
      expect(r.effectiveCec, isNull);
      expect(r.aluminumSaturation, isNull);
    });

    test('NBR 5891: SB 1,69 e T 4,00 dão V = 42,25 -> 42,2 (empate vai para o par)', () {
      final r = indices.calculate(sample('1.20', '0.40', '0.09', null, null, '2.31'));
      expect(r.baseSaturation.toString(), '42.2');
    });

    test('CTC total zero: erro de domínio', () {
      expect(
        () => indices.calculate(sample('0', '0', '0', null, null, '0')),
        throwsA(
          isA<AgroCalculationBusinessException>().having(
            (e) => e.errorCode,
            'code',
            AgroCalculationErrorCode.zeroTotalCec,
          ),
        ),
      );
    });
  });

  group('Lopes & Guilherme, Boletim Técnico 2, ANDA, 2004: exercício resolvido', () {
    // Ca 0,4; Mg 0,1; K 0,05; Al 1,5; H+Al 5,2 -> T = 5,75 (o manual imprime Ca 6,9, Mg 1,7 e K 0,9%).
    final manual = sample('0.4', '0.1', '0.05', null, '1.5', '5.2');

    test('participações na CTC e relações do manual', () {
      final b = balance.calculate(manual);
      expect(b.calciumSaturation.value.toString(), '7.0'); // 6,956 do manual: o calculador arredonda
      expect(b.magnesiumSaturation.value.toString(), '1.7');
      expect(b.potassiumSaturation.value.toString(), '0.9');
      expect(b.calciumMagnesiumRatio.value.toString(), '4.0');
      expect(b.calciumPotassiumRatio.value.toString(), '8.0');
      expect(b.magnesiumPotassiumRatio.value.toString(), '2.0');
      expect(b.calciumPlusMagnesiumPotassiumRatio.value.toString(), '10.0');
    });

    test('o manual conclui "grande desbalanço": só Ca/Mg está adequada', () {
      final b = balance.calculate(manual);
      expect(b.calciumMagnesiumRatio.interpretation, CationBalanceClass.adequate);
      expect(b.calciumPotassiumRatio.interpretation, CationBalanceClass.belowRange);
      expect(b.calciumSaturation.interpretation, CationBalanceClass.belowRange);
    });

    test('amostra equilibrada (Ca 6,5 / Mg 1,5 / K 0,3 em T = 10): 65%, 15%, 3%, tudo adequado', () {
      final b = balance.calculate(sample('6.5', '1.5', '0.3', null, null, '1.7'));
      expect(b.calciumSaturation.value.toString(), '65.0');
      expect(b.magnesiumPotassiumRatio.value.toString(), '5.0');
      for (final i in [b.calciumMagnesiumRatio, b.calciumSaturation, b.magnesiumSaturation, b.potassiumSaturation]) {
        expect(i.interpretation, CationBalanceClass.adequate);
      }
    });

    test('K igual a zero: relações com K vêm nulas com o motivo, sem erro', () {
      final b = balance.calculate(sample('2.5', '1.2', '0', null, '0.4', '6.0'));
      expect(b.calciumPotassiumRatio.value, isNull);
      expect(b.calciumPotassiumRatio.reason, 'Potássio igual a zero na amostra: relação Ca/K indefinida.');
    });
  });
}
