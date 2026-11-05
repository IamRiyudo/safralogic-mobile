/// Tradução do roteamento de `AgroCalculationController.java` (backend): cada
/// endpoint de cálculo lê o corpo, valida, calcula e monta a resposta.
///
/// Devolve um [CalculationOutcome] em vez de lançar, para a fachada
/// (`LocalCalculator`) e os testes de paridade tratarem os três finais do
/// servidor do mesmo jeito: resposta 200, erro de regra do domínio e violação
/// de validação (os dois últimos viram HTTP 400 no servidor).
library;

import '../enums/soil_region.dart';
import '../enums/liming_crop.dart';
import '../enums/simple_enums.dart';
import '../service/aluminum_calcium_magnesium_liming_calculator.dart';
import '../service/boletim100_gypsum_calculator.dart';
import '../service/cation_balance_calculator.dart';
import '../service/crop_defaults_resolver.dart';
import '../service/fertilization_recommender.dart';
import '../service/gypsum_requirement_calculator.dart';
import '../service/liming_requirement_calculator.dart';
import '../service/smp_liming_calculator.dart';
import '../service/soil_diagnosis_planner.dart';
import '../service/soil_fertility_indices_calculator.dart';
import '../service/soil_interpretation_service.dart';
import 'request_reader.dart';
import 'requests.dart';
import 'responses.dart';

sealed class CalculationOutcome {
  const CalculationOutcome();
}

/// Resposta 200: a árvore do JSON (ver `wire.dart`).
class CalculationOk extends CalculationOutcome {
  const CalculationOk(this.body);

  final Json body;
}

/// Resposta 200 que é uma lista (culturas).
class CalculationListOk extends CalculationOutcome {
  const CalculationListOk(this.items);

  final List<Json> items;
}

/// `AgroCalculationBusinessException`: regra do domínio recusou o pedido.
class CalculationBusinessError extends CalculationOutcome {
  const CalculationBusinessError(this.code, this.message);

  final AgroCalculationErrorCode code;
  final String message;
}

/// Violações do Bean Validation (mensagens ordenadas, como nos vetores).
class CalculationInvalid extends CalculationOutcome {
  const CalculationInvalid(this.violations);

  final List<String> violations;
}

class CalculationEndpoints {
  const CalculationEndpoints();

  static const _indices = SoilFertilityIndicesCalculator();
  static const _balance = CationBalanceCalculator();
  static const _liming = LimingRequirementCalculator();
  static const _smp = SmpLimingCalculator();
  static const _aluminumCalciumMagnesium = AluminumCalciumMagnesiumLimingCalculator();
  static const _gypsum = GypsumRequirementCalculator();
  static const _boletim100 = Boletim100GypsumCalculator();
  static const _interpretation = SoilInterpretationService();
  static const _fertilization = FertilizationService();
  static const _diagnosis = SoilDiagnosisPlanner();
  static const _cropDefaults = CropDefaultsResolver();

  /// [endpoint] é o sufixo do caminho (`soil-fertility-indices`, `liming-smp`...).
  CalculationOutcome run(String endpoint, Object? body) {
    final violations = RequestViolations();
    try {
      return CalculationOk(_dispatch(endpoint, body, violations));
    } on AgroCalculationBusinessException catch (e) {
      return CalculationBusinessError(e.errorCode, e.message);
    } on RequestViolations catch (e) {
      return CalculationInvalid([...e.messages]..sort());
    } on FormatException {
      // Número ou código ilegível: o servidor responde 400 antes de validar.
      return const CalculationInvalid(['Corpo da requisição ilegível.']);
    } on TypeError {
      return const CalculationInvalid(['Corpo da requisição ilegível.']);
    }
  }

  Json _dispatch(String endpoint, Object? body, RequestViolations v) {
    switch (endpoint) {
      case 'soil-fertility-indices':
        return fertilityIndicesJson(_indices.calculate(readRootSoilSample(body, v)));
      case 'cation-balance':
        return cationBalanceJson(_balance.calculate(readRootSoilSample(body, v)));
      case 'liming':
        final read = readLimingRequirement(body, v);
        return limingRequirementJson(_liming.calculate(read.domain), SoilRegion.ofUf(read.stateUf));
      case 'liming-smp':
        final read = readSmpLiming(body, v);
        return smpLimingJson(_smp.calculate(read.domain), SoilRegion.ofUf(read.stateUf));
      case 'liming-aluminum-calcium-magnesium':
        final read = readAluminumCalciumMagnesiumLiming(body, v);
        return aluminumCalciumMagnesiumLimingJson(
          _aluminumCalciumMagnesium.calculate(read.domain),
          SoilRegion.ofUf(read.stateUf),
        );
      case 'gypsum':
        final read = readGypsumRequirement(body, v);
        return gypsumRequirementJson(_gypsum.calculate(read.domain), SoilRegion.ofUf(read.stateUf));
      case 'gypsum-boletim-100':
        final read = readBoletim100Gypsum(body, v);
        return gypsumRequirementJson(_boletim100.calculate(read.domain), SoilRegion.ofUf(read.stateUf));
      case 'interpretation':
        return soilInterpretationJson(_interpretation.interpret(readInterpretationInput(body)));
      case 'fertilization':
        return fertilizationJson(_fertilization.recommend(readInterpretationInput(body), readFertilizationInput(body)));
      case 'diagnosis':
        return diagnosisPlanJson(_diagnosis.plan(readDiagnosisInput(body)));
      default:
        throw ArgumentError('Endpoint desconhecido: $endpoint');
    }
  }

  /// Consultas sem corpo do controller: `regions/{uf}`, `crop-defaults`,
  /// `liming-crops` e `gypsum-boletim-100-crops`. O resultado de lista vem em
  /// [CalculationListOk].
  CalculationOutcome query(String endpoint, Map<String, Object?> params) {
    switch (endpoint) {
      case 'regions':
        return CalculationOk(regionJson(SoilRegion.ofUf(params['uf'] as String?)));
      case 'crop-defaults':
        return CalculationOk(
          cropDefaultsJson(_cropDefaults.resolve(SoilRegion.ofUf(params['uf'] as String?), params['crop'] as String?)),
        );
      case 'liming-crops':
        return CalculationListOk([for (final crop in LimingCrop.values) limingCropJson(crop)]);
      case 'gypsum-boletim-100-crops':
        return CalculationListOk([for (final crop in Boletim100GypsumCrop.values) boletim100CropJson(crop)]);
      default:
        throw ArgumentError('Consulta desconhecida: $endpoint');
    }
  }
}
