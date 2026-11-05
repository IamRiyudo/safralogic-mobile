import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'calculator_inputs.dart';
import 'calculator_method.dart';
import 'calculator_repository.dart';
import 'engine/api/calculation_endpoints.dart';
import 'engine/api/wire.dart';
import 'engine/document/soil_calculation_csv.dart';
import 'engine/rules_version.dart';

/// A calculadora agronômica rodando no aparelho, sem sinal.
///
/// Fachada com a mesma entrada e a mesma saída dos pedidos que o
/// [CalculatorRepository] faz ao servidor: [calculate] recebe o `body` que iria
/// no POST de `/agro-calculations/*` e devolve o JSON que o servidor devolveria
/// (texto fica texto, com a escala do Java; número vira `int` ou `double`).
/// [region], [cropDefaults], [limingCrops] e [gypsumCrops] fazem o papel dos GET.
///
/// A regra agronômica é a do backend traduzida linha a linha (ver
/// `engine/`), com a paridade provada por vetores gerados pelo Java
/// (`test/fixtures/calculator/README.md`). O servidor continua mandando: o
/// cálculo salvo sobe só com a entrada e o servidor recalcula.
///
/// Erro de entrada ou de regra vira [DioException] com `response.statusCode`
/// 400 e `response.data` `{message, messages}`, como o servidor responde, para
/// `errorText` das telas funcionar sem mudança.
class LocalCalculator {
  const LocalCalculator([this._endpoints = const CalculationEndpoints()]);

  final CalculationEndpoints _endpoints;

  /// Versão das regras (ver `engine/rules_version.dart`).
  String get version => rulesVersion;

  /// Equivale a `CalculatorRepository.calculate`.
  Future<Map<String, dynamic>> calculate(
    CalcMethod method,
    Map<String, dynamic> body, {
    bool boletim100 = false,
  }) async {
    final path = method.path(boletim100: boletim100);
    final outcome = _endpoints.run(path, body);
    return _body(outcome, '/agro-calculations/$path');
  }

  /// Equivale a `CalculatorRepository.region`.
  Future<RegionInfo> region(String uf) async {
    final body = _body(_endpoints.query('regions', {'uf': uf}), '/agro-calculations/regions/$uf');
    return RegionInfo.fromJson(body);
  }

  /// Equivale a `CalculatorRepository.cropDefaults`.
  Future<CropSuggestion> cropDefaults(String? uf, String? crop) async {
    final body = _body(_endpoints.query('crop-defaults', {'uf': uf, 'crop': crop}), '/agro-calculations/crop-defaults');
    return CropSuggestion.fromJson(body);
  }

  /// Equivale a `CalculatorRepository.limingCrops` (Quadro 8.1 da 5ª Aproximação).
  Future<List<CropOption>> limingCrops() async => _options('liming-crops');

  /// Equivale a `CalculatorRepository.gypsumCrops` (Boletim 100).
  Future<List<CropOption>> gypsumCrops() async => _options('gypsum-boletim-100-crops');

  /// Interpretação de uma camada do laudo pelo manual da região (no servidor,
  /// `GET /soil-analyses/{id}/layers/{layerId}/interpretation`; o servidor monta
  /// a entrada do banco, aqui quem chama passa a camada: ver
  /// `readInterpretationInput` em `engine/api/requests.dart`).
  Future<Map<String, dynamic>> interpret(Map<String, dynamic> layer) async =>
      _body(_endpoints.run('interpretation', layer), '/soil-analyses/layers/interpretation');

  /// Adubação de soja ou milho de uma camada (no servidor, `POST
  /// /soil-analyses/{id}/layers/{layerId}/fertilization`). A entrada é a da
  /// camada mais o objeto `fertilization` com `expectedYield`, `croppingOrder`,
  /// `previousCrop` e `cropHistory`.
  Future<Map<String, dynamic>> fertilization(Map<String, dynamic> layerWithInput) async =>
      _body(_endpoints.run('fertilization', layerWithInput), '/soil-analyses/layers/fertilization');

  /// Diagnóstico do laudo (no servidor, `GenerateSoilDiagnosisService`): o plano
  /// do que calcular em cada camada, com o pedido de cada cálculo, e as
  /// pendências em texto. Não chama IA. Gravar cada cálculo é com a camada de dados.
  /// Entrada: `report.fieldId`, `layers` e `fields` (ver `readDiagnosisInput`).
  Future<Map<String, dynamic>> diagnose(Map<String, dynamic> report) async =>
      _body(_endpoints.run('diagnosis', report), '/soil-analyses/diagnosis');

  /// CSV do histórico de cálculos do talhão (no servidor, `GET
  /// /reports/fields/{id}/soil-calculations/csv`), a partir dos documentos já
  /// montados do histórico local.
  Uint8List csv(List<SoilCalculationDocument> documents) => SoilCalculationCsv.write(documents);

  List<CropOption> _options(String endpoint) {
    final outcome = _endpoints.query(endpoint, const {});
    final items = outcome is CalculationListOk ? (toWire(outcome.items) as List) : const [];
    return [for (final item in items.whereType<Map>()) CropOption.fromJson(item.cast<String, dynamic>())];
  }

  Map<String, dynamic> _body(CalculationOutcome outcome, String path) {
    switch (outcome) {
      case CalculationOk(:final body):
        return (toWire(body) as Map).cast<String, dynamic>();
      case CalculationListOk():
        throw StateError('Resposta em lista não é um objeto: $path');
      case CalculationBusinessError(:final message):
        throw _badRequest(path, message, [message]);
      case CalculationInvalid(:final violations):
        throw _badRequest(path, violations.isEmpty ? 'Dados inválidos.' : violations.first, violations);
    }
  }

  DioException _badRequest(String path, String message, List<String> messages) {
    final options = RequestOptions(path: path);
    return DioException.badResponse(
      statusCode: 400,
      requestOptions: options,
      response: Response<Map<String, dynamic>>(
        requestOptions: options,
        statusCode: 400,
        data: {'message': message, 'messages': messages},
      ),
    );
  }
}
