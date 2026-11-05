import 'package:flutter/widgets.dart';

import '../../../app_scope.dart';
import '../../../core/sync/engine/local_data.dart';
import '../../../core/sync/engine/record_store.dart';
import '../../calculator/local_calculator.dart';
import '../../common/user_error.dart';
import '../local_report.dart';
import 'local_layer_review.dart';
import 'review_models.dart';

/// Um cultivo anterior para o N do milho no Cerrado (`CropHistoryItem`).
class CropHistoryItem {
  const CropHistoryItem({required this.type, required this.sacksPerHectare, required this.yearsAgo});

  /// `LEGUME`, `MIXED_OR_FALLOW` ou `GRASS`.
  final String type;

  /// Sacos de 60 kg por hectare, de 0 a 400.
  final double sacksPerHectare;

  /// Há quantos anos: 1, 2 ou 3.
  final int yearsAgo;

  Map<String, Object?> toJson() => {'type': type, 'sacksPerHectare': sacksPerHectare, 'yearsAgo': yearsAgo};
}

/// Pedido da adubação da camada (`FertilizationRequestBody`).
class FertilizationRequest {
  const FertilizationRequest({
    required this.expectedYield,
    this.croppingOrder,
    this.previousCrop,
    this.cropHistory = const [],
  });

  /// t/ha, como o backend recebe (ponto decimal).
  final double expectedYield;
  final String? croppingOrder;
  final String? previousCrop;
  final List<CropHistoryItem> cropHistory;

  static const minYield = 0.1;
  static const maxYield = 30.0;
  static const maxHistory = 3;

  /// O que o pedido tem de errado, nas palavras do servidor. O cálculo local
  /// não valida: quem monta a tela confere antes (`FertilizationRequestBody`).
  static String? violation(double? expectedYield, [List<CropHistoryItem> history = const []]) {
    if (expectedYield == null || expectedYield < minYield || expectedYield > maxYield) {
      return 'A produtividade esperada deve ficar entre 0,1 e 30 t/ha.';
    }
    if (history.length > maxHistory) return 'Informe no máximo 3 cultivos anteriores.';
    for (final item in history) {
      if (item.sacksPerHectare < 0 || item.sacksPerHectare > 400) {
        return 'Os sacos por hectare de um cultivo anterior devem ficar entre 0 e 400.';
      }
      if (item.yearsAgo < 1 || item.yearsAgo > 3) return 'Há quantos anos um cultivo anterior foi feito: 1, 2 ou 3.';
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'expectedYield': expectedYield,
    'croppingOrder': croppingOrder,
    'previousCrop': previousCrop,
    'cropHistory': [for (final item in cropHistory) item.toJson()],
  };
}

/// A revisão do laudo lê e grava no aparelho. A classe e a dose saem do
/// `LocalCalculator`, com as camadas do banco; a correção de um teor e a ligação
/// da amostra a um talhão gravam e sobem pela fila. A conferência dos índices é
/// refeita pelo servidor quando a correção sobe.
class SoilReviewRepository {
  SoilReviewRepository({required this._local, this._calculator = const LocalCalculator()})
    : _report = LocalReport(_local);

  /// Repositório do app aberto.
  factory SoilReviewRepository.of(BuildContext context) =>
      SoilReviewRepository(local: AppScope.of(context).local);

  final LocalData _local;
  final LocalCalculator _calculator;
  final LocalReport _report;

  Future<ReviewedAnalysis> analysis(int analysisId) async {
    final json = await _report.analysis(analysisId);
    if (json == null) throw userError('Laudo não encontrado neste aparelho.');
    return ReviewedAnalysis.fromJson(json);
  }

  /// Todas as camadas do laudo, na ordem em que ele as imprime.
  Future<List<SoilLayer>> layers(int analysisId) async => [
    for (final json in await _report.layers(analysisId)) SoilLayer.fromJson(json),
  ];

  /// Corrige (ou confirma, com corpo vazio) uma camada. Cada valor vai como
  /// texto com ponto decimal, na unidade de [units]; `null` apaga o teor.
  Future<SoilLayer> review(
    int analysisId,
    int layerId, {
    required Map<ReviewField, String?> values,
    required Map<ReviewField, ReviewUnit> units,
  }) async {
    final layer = await _layer(layerId);
    final correction = correctLayer(layer, values: values, units: units);
    await _local.update(
      'soil-analysis-layers',
      layerId,
      data: correction.layer,
      request: SyncRequest(
        method: 'PATCH',
        path: await _layerPath(analysisId, layerId),
        body: correction.body,
      ),
    );
    return SoilLayer.fromJson(correction.layer);
  }

  /// Liga a amostra a um talhão da mesma fazenda (`fieldId` nulo desliga).
  Future<SoilLayer> link(int analysisId, int layerId, {int? fieldId, int? depthFromCm, int? depthToCm}) async {
    final layer = await _layer(layerId);
    final analysis = await _report.analysis(analysisId);
    if (fieldId != null && analysis != null) await _requireSameFarm(analysis, fieldId);
    final data = _linked(layer, fieldId, depthFromCm, depthToCm);
    await _local.update(
      'soil-analysis-layers',
      layerId,
      data: data,
      request: SyncRequest(
        method: 'PUT',
        path: '${await _layerPath(analysisId, layerId)}/field',
        body: {
          'fieldId': fieldId == null ? null : await _local.refOf('fields', fieldId),
          'depthFromCm': depthFromCm,
          'depthToCm': depthToCm,
        },
      ),
    );
    return SoilLayer.fromJson(data);
  }

  Future<LayerInterpretation> interpretation(int analysisId, int layerId) async {
    final input = await _input(analysisId, layerId);
    return LayerInterpretation.fromJson(await _calculator.interpret(input));
  }

  Future<Fertilization> fertilization(int analysisId, int layerId, FertilizationRequest request) async {
    final problem = FertilizationRequest.violation(request.expectedYield, request.cropHistory);
    if (problem != null) throw userError(problem);
    final input = await _input(analysisId, layerId);
    return Fertilization.fromJson(await _calculator.fertilization({...input, 'fertilization': request.toJson()}));
  }

  Future<Map<String, dynamic>> _input(int analysisId, int layerId) async {
    final analysis = await _report.analysis(analysisId);
    if (analysis == null) throw userError('Laudo não encontrado neste aparelho.');
    final layers = await _report.layers(analysisId);
    final layer = layers.where((l) => l['id'] == layerId).firstOrNull;
    if (layer == null) throw userError('Camada não encontrada neste aparelho.');
    return _report.interpretationInput(analysis, layer, layers);
  }

  Future<Map<String, dynamic>> _layer(int layerId) async {
    final layer = await _local.byId('soil-analysis-layers', layerId);
    if (layer == null) throw userError('Camada não encontrada neste aparelho.');
    return layer;
  }

  Future<String> _layerPath(int analysisId, int layerId) async =>
      '/soil-analyses/${await _local.refOf('soil-analyses', analysisId)}'
      '/layers/${await _local.refOf('soil-analysis-layers', layerId)}';

  Future<void> _requireSameFarm(Map<String, dynamic> analysis, int fieldId) async {
    final target = await _local.byId('fields', fieldId);
    final home = await _local.byId('fields', analysis['fieldId'] as int);
    if (target != null && home != null && target['farmId'] != home['farmId']) {
      throw userError('O talhão é de outra fazenda: a amostra só vai para um talhão da fazenda do laudo.');
    }
  }

  /// A camada ligada (ou solta) como o servidor a deixa (`LinkSoilSampleToFieldService`).
  static Map<String, dynamic> _linked(Map<String, dynamic> layer, int? fieldId, int? from, int? to) {
    if (fieldId == null) {
      final next = {...layer, 'fieldId': null};
      // Desligar leva junto a profundidade que só existia por causa da ligação.
      if (layer['depthFromLink'] == true) {
        next
          ..['depthFromCm'] = null
          ..['depthToCm'] = null
          ..['depthFromLink'] = null;
      }
      return next;
    }
    if (from == null && to == null) return {...layer, 'fieldId': fieldId};
    if (from == null || to == null || from < 0 || to > 100 || from >= to) {
      throw userError('Informe a camada com início e fim, de 0 a 100 cm, o início antes do fim.');
    }
    if (layer['depthFromCm'] != null && layer['depthFromLink'] != true) {
      throw userError('O laudo já informa a profundidade desta amostra: ela não é trocada na ligação.');
    }
    return {...layer, 'fieldId': fieldId, 'depthFromCm': from, 'depthToCm': to, 'depthFromLink': true};
  }
}
