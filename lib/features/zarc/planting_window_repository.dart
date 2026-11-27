import 'package:dio/dio.dart';

import 'planting_window_models.dart';

/// A janela de plantio do ZARC do talhão (`GET /fields/{id}/planting-window`), a
/// mesma do web. Não há sincronização do ZARC no backend: a leitura é online.
class PlantingWindowRepository {
  PlantingWindowRepository(this._dio);

  final Dio _dio;

  /// [soilCode] escolhe o grupo de solo no lugar do calculado do laudo; só consulta.
  Future<PlantingWindow> window(int fieldId, {int? soilCode}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/fields/$fieldId/planting-window',
      queryParameters: {'soilCode': ?soilCode},
    );
    return PlantingWindow.fromJson(response.data ?? const {});
  }
}
