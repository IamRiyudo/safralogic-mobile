/// Tradução do roteamento de `AgroCalculationController.java` (backend): cada
/// endpoint de cálculo lê o corpo, valida, calcula e monta a resposta.
///
/// Devolve um [CalculationOutcome] em vez de lançar, para a fachada
/// (`LocalCalculator`) e os testes de paridade tratarem os três finais do
/// servidor do mesmo jeito: resposta 200, erro de regra do domínio e violação
/// de validação (os dois últimos viram HTTP 400 no servidor).
library;

import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import '../service/cation_balance_calculator.dart';
import '../service/soil_fertility_indices_calculator.dart';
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

  /// [endpoint] é o sufixo do caminho (`soil-fertility-indices`, `liming-smp`...).
  CalculationOutcome run(String endpoint, Object? body) {
    final violations = RequestViolations();
    try {
      return CalculationOk(_dispatch(endpoint, body, violations));
    } on AgroCalculationBusinessException catch (e) {
      return CalculationBusinessError(e.errorCode, e.message);
    } on RequestViolations catch (e) {
      return CalculationInvalid([...e.messages]..sort());
    }
  }

  Json _dispatch(String endpoint, Object? body, RequestViolations v) {
    switch (endpoint) {
      case 'soil-fertility-indices':
        return fertilityIndicesJson(_indices.calculate(readRootSoilSample(body, v)));
      case 'cation-balance':
        return cationBalanceJson(_balance.calculate(readRootSoilSample(body, v)));
      default:
        throw ArgumentError('Endpoint desconhecido: $endpoint');
    }
  }

  // Evita aviso de import não usado enquanto os demais endpoints não entram.
  // ignore: unused_element
  static SoilRegion _region(String? uf) => SoilRegion.ofUf(uf);
}
