import 'package:dio/dio.dart';

import 'review_models.dart';

/// Pedido da adubação da camada (`FertilizationRequestBody`).
class FertilizationRequest {
  const FertilizationRequest({required this.expectedYield, this.croppingOrder, this.previousCrop});

  /// t/ha, como o backend recebe (ponto decimal).
  final double expectedYield;
  final String? croppingOrder;
  final String? previousCrop;

  Map<String, Object?> toJson() => {
        'expectedYield': expectedYield,
        'croppingOrder': croppingOrder,
        'previousCrop': previousCrop,
      };
}

/// Acesso à API da revisão do laudo. A conversão de unidade, a reconferência dos
/// índices, as classes e a dose são do backend; aqui só vão e voltam os dados.
class SoilReviewRepository {
  SoilReviewRepository(this._dio);

  final Dio _dio;

  Map<String, dynamic> _map(Object? data) => ((data as Map?) ?? const {}).cast<String, dynamic>();

  Future<ReviewedAnalysis> analysis(int analysisId) async {
    final response = await _dio.get<dynamic>('/soil-analyses/$analysisId');
    return ReviewedAnalysis.fromJson(_map(response.data));
  }

  /// Todas as camadas do laudo numa requisição.
  Future<List<SoilLayer>> layers(int analysisId) async {
    final response = await _dio.get<dynamic>('/soil-analyses/$analysisId/layers');
    final data = response.data;
    return [
      if (data is List)
        for (final item in data.whereType<Map>()) SoilLayer.fromJson(item.cast<String, dynamic>()),
    ];
  }

  /// Corrige (ou confirma, com corpo vazio) uma camada. Cada valor vai como
  /// texto com ponto decimal, na unidade de [units]; `null` apaga o teor.
  Future<SoilLayer> review(
    int analysisId,
    int layerId, {
    required Map<ReviewField, String?> values,
    required Map<ReviewField, ReviewUnit> units,
  }) async {
    final response = await _dio.patch<dynamic>(
      '/soil-analyses/$analysisId/layers/$layerId',
      data: {
        'values': {for (final e in values.entries) e.key.code: e.value},
        'units': {for (final e in units.entries) e.key.code: e.value.code},
      },
    );
    return SoilLayer.fromJson(_map(response.data));
  }

  /// Liga a amostra a um talhão da mesma fazenda (`fieldId` nulo desliga).
  Future<SoilLayer> link(int analysisId, int layerId, {int? fieldId, int? depthFromCm, int? depthToCm}) async {
    final response = await _dio.put<dynamic>(
      '/soil-analyses/$analysisId/layers/$layerId/field',
      data: {'fieldId': fieldId, 'depthFromCm': depthFromCm, 'depthToCm': depthToCm},
    );
    return SoilLayer.fromJson(_map(response.data));
  }

  Future<LayerInterpretation> interpretation(int analysisId, int layerId) async {
    final response = await _dio.get<dynamic>('/soil-analyses/$analysisId/layers/$layerId/interpretation');
    return LayerInterpretation.fromJson(_map(response.data));
  }

  Future<Fertilization> fertilization(int analysisId, int layerId, FertilizationRequest request) async {
    final response = await _dio.post<dynamic>(
      '/soil-analyses/$analysisId/layers/$layerId/fertilization',
      data: request.toJson(),
    );
    return Fertilization.fromJson(_map(response.data));
  }
}
