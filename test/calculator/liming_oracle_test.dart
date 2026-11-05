import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/liming_crop.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/simple_enums.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/units.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/domain_requests.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/inputs.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/soil_sample.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/aluminum_calcium_magnesium_liming_calculator.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/liming_requirement_calculator.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/smp_liming_calculator.dart';

/// Oráculo das fórmulas de calagem: exemplos numéricos das fontes, portados dos
/// testes do backend. Valores esperados vêm dos manuais, nunca da implementação.
JavaDecimal d(String s) => JavaDecimal.parse(s);

SoilSample sample(String ca, String mg, String k, String? al, String hAl) =>
    SoilSample(d(ca), d(mg), d(k), null, al == null ? null : d(al), d(hAl), CationUnit.cmolcDm3);

void main() {
  group('Sousa & Lobato, Circular Técnica 33, Embrapa-CPAC, 1996 (T = 10, V1 = 40%)', () {
    const calculator = LimingRequirementCalculator();
    LimingRequirementDomainRequest request(String target, String prnt, {String? area, LimeApplication? app}) =>
        LimingRequirementDomainRequest(
          sample('2.5', '1.2', '0.3', '0.4', '6.0'),
          d(target),
          d(prnt),
          area == null ? null : d(area),
          app,
          null,
        );

    test('V2 70 e PRNT 100: NC 3,00 t/ha; V1 40,0; T 10,00; f 1,00', () {
      final r = calculator.calculate(request('70', '100'));
      expect(r.currentBaseSaturation.toString(), '40.0');
      expect(r.totalCec.toString(), '10.00');
      expect(r.correctionFactor.toString(), '1.00');
      expect(r.dosePerHectareTons.toString(), '3.00');
    });

    test('PRNT 85: f 1,18 e dose 3,53 (3,5294 -> 3,53)', () {
      final r = calculator.calculate(request('70', '85'));
      expect(r.correctionFactor.toString(), '1.18');
      expect(r.dosePerHectareTons.toString(), '3.53');
    });

    test('V2 50 (alvo do Cerrado): 1,00 t/ha; V1 acima do alvo: 0,00 e sem total', () {
      expect(calculator.calculate(request('50', '100')).dosePerHectareTons.toString(), '1.00');
      final zero = calculator.calculate(request('35', '100'));
      expect(zero.dosePerHectareTons.toString(), '0.00');
      expect(zero.totalTons, isNull);
    });

    test('área 12,5 ha: total 37,50 t', () {
      expect(calculator.calculate(request('70', '100', area: '12.5')).totalTons.toString(), '37.50');
    });

    test('PRNT zero: erro de domínio', () {
      expect(
        () => calculator.calculate(request('70', '0')),
        throwsA(
          isA<AgroCalculationBusinessException>().having(
            (e) => e.errorCode,
            'code',
            AgroCalculationErrorCode.negativeValue,
          ),
        ),
      );
    });

    test('5ª Aproximação (CFSEMG, 1999, cap. 8): NC 3 t/ha, 30 cm, PRNT 80 -> QC 5,625 = 5,62 (NBR 5891)', () {
      final r = calculator.calculate(request('70', '80', app: LimeApplication.of(d('30'), d('100'))));
      expect(r.dosePerHectareTons.toString(), '5.62');
    });
  });

  group('Manual de calagem RS/SC, 11. ed., SBCS, 2016, Tabela 5.2 (28 linhas extraídas do PDF oficial, p. 70)', () {
    const calculator = SmpLimingCalculator();
    const table = <String, List<String>>{
      '4.4': ['15.0', '21.0', '29.0'],
      '4.5': ['12.5', '17.3', '24.0'],
      '4.6': ['10.9', '15.1', '20.0'],
      '4.7': ['9.6', '13.3', '17.5'],
      '4.8': ['8.5', '11.9', '15.7'],
      '4.9': ['7.7', '10.7', '14.2'],
      '5.0': ['6.6', '9.9', '13.3'],
      '5.1': ['6.0', '9.1', '12.3'],
      '5.2': ['5.3', '8.3', '11.3'],
      '5.3': ['4.8', '7.5', '10.4'],
      '5.4': ['4.2', '6.8', '9.5'],
      '5.5': ['3.7', '6.1', '8.6'],
      '5.6': ['3.2', '5.4', '7.8'],
      '5.7': ['2.8', '4.8', '7.0'],
      '5.8': ['2.3', '4.2', '6.3'],
      '5.9': ['2.0', '3.7', '5.6'],
      '6.0': ['1.6', '3.2', '4.9'],
      '6.1': ['1.3', '2.7', '4.3'],
      '6.2': ['1.0', '2.2', '3.7'],
      '6.3': ['0.8', '1.8', '3.1'],
      '6.4': ['0.6', '1.4', '2.6'],
      '6.5': ['0.4', '1.1', '2.1'],
      '6.6': ['0.2', '0.8', '1.6'],
      '6.7': ['0', '0.5', '1.2'],
      '6.8': ['0', '0.3', '0.8'],
      '6.9': ['0', '0.2', '0.5'],
      '7.0': ['0', '0', '0.2'],
      '7.1': ['0', '0', '0'],
    };

    SmpLimingDomainRequest request(String smp, TargetPh ph, String prnt, {LimeApplication? app, String? area}) =>
        SmpLimingDomainRequest(d(smp), ph, d(prnt), area == null ? null : d(area), app, null, null, null, null);

    test('cada linha do manual devolve a dose tabelada nas três colunas', () {
      for (final entry in table.entries) {
        for (final (i, ph) in TargetPh.values.indexed) {
          final dose = calculator.calculate(request(entry.key, ph, '100')).tabulatedDoseTons;
          expect(dose.compareTo(d(entry.value[i])), 0, reason: 'SMP ${entry.key} ${ph.label}');
        }
      }
    });

    test('SMP 5,6 e pH 6,0 = 5,4 t/ha; com PRNT 96 o empate exato 5,625 vai para 5,62', () {
      expect(calculator.calculate(request('5.6', TargetPh.ph60, '96')).dosePerHectareTons.toString(), '5.62');
    });

    test('SMP 5,8, pH 6,5 e PRNT 138: 6,3 x 100/138 = 4,57', () {
      expect(calculator.calculate(request('5.8', TargetPh.ph65, '138')).dosePerHectareTons.toString(), '4.57');
    });

    test('cap. 3: 0-30 cm recebe 1,5 x a dose de 0-20 cm (4,8 x 1,5 = 7,2)', () {
      final r = calculator.calculate(request('5.7', TargetPh.ph60, '100', app: LimeApplication.of(d('30'), null)));
      expect(r.referenceDosePerHectareTons.toString(), '4.80');
      expect(r.dosePerHectareTons.toString(), '7.20');
    });

    test('acima da última linha (7,1) não indica calcário', () {
      expect(calculator.calculate(request('7.4', TargetPh.ph65, '100')).tabulatedDoseTons.signum, 0);
    });
  });

  group('5ª Aproximação (CFSEMG, 1999, cap. 8, p. 51): exemplo resolvido do cafeeiro', () {
    const calculator = AluminumCalciumMagnesiumLimingCalculator();
    // Al 0,8; Ca 0,1; Mg 0,1; K 0,01 -> SB 0,21, t 1,01, T 8,01 (cafeeiro: mt 25, X 3,5 do Quadro 8.1).
    SoilSample manual() => sample('0.1', '0.1', '0.01', '0.8', '7.8');
    AluminumCalciumMagnesiumLimingDomainRequest coffee({
      String? clay,
      String? remainingP,
      String prnt = '100',
      LimeApplication? app,
    }) => AluminumCalciumMagnesiumLimingDomainRequest(
      manual(),
      clay == null ? null : d(clay),
      remainingP == null ? null : d(remainingP),
      d('25'),
      d('3.5'),
      d(prnt),
      null,
      app,
      null,
      null,
    );

    test('pela argila 60%: Y 3, CA 1,64, CD 3,30, NC 4,94 t/ha', () {
      final r = calculator.calculate(coffee(clay: '60'));
      expect(r.bufferCapacity.toString(), '3.00');
      expect(r.effectiveCec.toString(), '1.01');
      expect(r.acidityCorrectionTons.toString(), '1.64');
      expect(r.deficiencyCorrectionTons.toString(), '3.30');
      expect(r.requirementTons.toString(), '4.94');
    });

    test('pelo P-rem 9,4 mg/L: Y 2,96, CA 1,62, NC 4,92 t/ha', () {
      final r = calculator.calculate(coffee(remainingP: '9.4'));
      expect(r.bufferCapacity.toString(), '2.96');
      expect(r.acidityCorrectionTons.toString(), '1.62');
      expect(r.requirementTons.toString(), '4.92');
    });

    test('o P-rem tem preferência sobre a argila', () {
      expect(calculator.calculate(coffee(clay: '60', remainingP: '9.4')).requirementTons.toString(), '4.92');
    });

    test('Solo 8 (Urrea Ramírez, UFV): Al 0 não desconta o Ca+Mg que falta; NC 0,21 t/ha', () {
      final soil8 = sample('1.23', '0.56', '0.11', '0', '0.5');
      final r = calculator.calculate(
        AluminumCalciumMagnesiumLimingDomainRequest(
          soil8,
          null,
          d('50'),
          d('15'),
          d('2'),
          d('100'),
          null,
          null,
          null,
          null,
        ),
      );
      expect(r.acidityCorrectionTons.toString(), '0.00');
      expect(r.requirementTons.toString(), '0.21');
    });

    test('cultura COFFEE do Quadro 8.1 dá o mesmo NC 4,94 que o mt/X digitados', () {
      final r = calculator.calculate(
        AluminumCalciumMagnesiumLimingDomainRequest(
          manual(),
          d('60'),
          null,
          null,
          null,
          d('100'),
          null,
          null,
          LimingCrop.coffee,
          null,
        ),
      );
      expect(r.requirementTons.toString(), '4.94');
    });

    test('sem P-rem nem argila: erro de domínio', () {
      expect(
        () => calculator.calculate(coffee()),
        throwsA(
          isA<AgroCalculationBusinessException>().having(
            (e) => e.errorCode,
            'code',
            AgroCalculationErrorCode.missingValue,
          ),
        ),
      );
    });
  });
}
