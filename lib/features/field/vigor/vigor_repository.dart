import 'package:dio/dio.dart';

import 'vigor_models.dart';

/// O vigor da lavoura de um talhão (`GET /ndvi/fields/{id}/series`), o mesmo que o
/// web chama em `buscarVigorDoTalhao`. O backend não sincroniza o NDVI: a leitura é
/// online e, sem sinal, o erro de rede sobe para a tela escrever "Sem conexão".
class VigorRepository {
  VigorRepository(this._dio);

  final Dio _dio;

  /// Sem [period], o servidor escolhe as duas safras mais recentes.
  Future<VigorSeries> series(
    int fieldId, {
    ({String from, String to})? period,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/ndvi/fields/$fieldId/series',
      queryParameters: period == null
          ? null
          : {'from': period.from, 'to': period.to},
    );
    return VigorSeries.fromJson(response.data ?? const <String, dynamic>{});
  }
}
