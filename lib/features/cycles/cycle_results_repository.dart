import 'package:dio/dio.dart';

import 'cycle_models.dart';

/// Resultado econômico da safra: leitura do servidor, que faz a conta
/// (Embrapa, Circular Técnica 102). O app não recalcula nada: sem sinal, a tela
/// diz isso e oferece tentar de novo.
class CycleResultsRepository {
  CycleResultsRepository(this._dio);

  final Dio _dio;

  Future<CycleResult> result(int cycleId) async {
    final r = await _dio.get<dynamic>('/cycles/$cycleId/result');
    return CycleResult.fromJson(r.data as Map<String, dynamic>);
  }

  /// O resultado de cada safra do talhão, da mais recente à mais antiga.
  Future<List<CycleResult>> ofField(int fieldId) async {
    final r = await _dio.get<dynamic>('/fields/$fieldId/cycles/results');
    final data = r.data;
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(CycleResult.fromJson).toList();
  }
}
