import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/simple_enums.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/units.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/domain_requests.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/boletim100_gypsum_calculator.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/gypsum_requirement_calculator.dart';

/// Oráculo do gesso: exemplos das fontes, portados dos testes do backend.
JavaDecimal d(String s) => JavaDecimal.parse(s);

void main() {
  group('Sousa, Lobato & Rein, Circular Técnica 32, Embrapa Cerrados, 2005', () {
    const calculator = GypsumRequirementCalculator();
    GypsumRequirementDomainRequest request(String clay, ClayUnit unit, CropCycleType cycle, {String? al, String? ca}) =>
        GypsumRequirementDomainRequest(
          d(clay),
          unit,
          cycle,
          al == null ? null : d(al),
          ca == null ? null : d(ca),
          CationUnit.cmolcDm3,
          null,
          null,
        );

    test('anuais: DG = 50 x argila (35% -> 1750 kg/ha); perenes: 75 x argila (2625)', () {
      expect(
        calculator.calculate(request('35', ClayUnit.percent, CropCycleType.annual)).dosePerHectareKg.toString(),
        '1750',
      );
      expect(
        calculator.calculate(request('35', ClayUnit.percent, CropCycleType.perennial)).dosePerHectareKg.toString(),
        '2625',
      );
    });

    test('argila em g/kg: 350 g/kg equivalem a 35%', () {
      expect(
        calculator.calculate(request('350', ClayUnit.gKg, CropCycleType.annual)).dosePerHectareKg.toString(),
        '1750',
      );
    });

    test(
      'indicado com m% acima de 20 ou Ca abaixo de 0,5 cmolc/dm3; sem dado é indeterminado, nunca "não precisa"',
      () {
        expect(
          calculator
              .calculate(request('35', ClayUnit.percent, CropCycleType.annual, al: '25', ca: '1.0'))
              .recommendation,
          GypsumRecommendation.recommended,
        );
        expect(
          calculator
              .calculate(request('35', ClayUnit.percent, CropCycleType.annual, al: '10', ca: '0.3'))
              .recommendation,
          GypsumRecommendation.recommended,
        );
        expect(
          calculator
              .calculate(request('35', ClayUnit.percent, CropCycleType.annual, al: '10', ca: '1.0'))
              .recommendation,
          GypsumRecommendation.notRecommended,
        );
        expect(
          calculator.calculate(request('35', ClayUnit.percent, CropCycleType.annual)).recommendation,
          GypsumRecommendation.undetermined,
        );
      },
    );
  });

  group('Raij et al., Boletim 100, IAC, 2. ed., 1996, item 6.4', () {
    const calculator = Boletim100GypsumCalculator();
    Boletim100GypsumDomainRequest request(
      String clay,
      ClayUnit unit, {
      Boletim100GypsumCrop? crop,
      String? al,
      String? ca,
      CationUnit? caUnit,
      String? area,
    }) => Boletim100GypsumDomainRequest(
      d(clay),
      unit,
      crop,
      al == null ? null : d(al),
      ca == null ? null : d(ca),
      caUnit,
      area == null ? null : d(area),
      null,
    );

    test('NG = 6 x argila em g/kg: 600 g/kg -> 3600 kg/ha; 35% = 350 g/kg -> 2100', () {
      expect(calculator.calculate(request('600', ClayUnit.gKg)).dosePerHectareKg.toString(), '3600');
      expect(calculator.calculate(request('35', ClayUnit.percent)).dosePerHectareKg.toString(), '2100');
    });

    test('área 10 ha: total = 21000 kg', () {
      expect(calculator.calculate(request('35', ClayUnit.percent, area: '10')).totalKg.toString(), '21000');
    });

    test('limite de alumínio: 40% no geral e na cana, 50% no café e na alfafa', () {
      GypsumRecommendation at(Boletim100GypsumCrop crop, String al) =>
          calculator.calculate(request('35', ClayUnit.percent, crop: crop, al: al)).recommendation;
      expect(at(Boletim100GypsumCrop.general, '45'), GypsumRecommendation.recommended);
      expect(at(Boletim100GypsumCrop.coffee, '45'), GypsumRecommendation.notRecommended);
      expect(at(Boletim100GypsumCrop.coffee, '51'), GypsumRecommendation.recommended);
      expect(at(Boletim100GypsumCrop.sugarcane, '45'), GypsumRecommendation.recommended);
    });

    test('cálcio abaixo de 4 mmolc/dm3; em cmolc/dm3 o valor é comparado na unidade do manual', () {
      expect(
        calculator.calculate(request('35', ClayUnit.percent, ca: '3.9', caUnit: CationUnit.mmolcDm3)).recommendation,
        GypsumRecommendation.recommended,
      );
      expect(
        calculator.calculate(request('35', ClayUnit.percent, ca: '0.5', caUnit: CationUnit.cmolcDm3)).recommendation,
        GypsumRecommendation.notRecommended,
      );
    });

    test('argila negativa é recusada', () {
      expect(
        () => calculator.calculate(request('-5', ClayUnit.gKg)),
        throwsA(
          isA<AgroCalculationBusinessException>().having(
            (e) => e.errorCode,
            'code',
            AgroCalculationErrorCode.negativeValue,
          ),
        ),
      );
    });
  });
}
