import 'package:dio/dio.dart';

import 'cycle_models.dart';

/// Safras do talhão. A API não tem edição de safra: só iniciar (nome e data
/// saem da cultura do talhão) e encerrar (data de hoje).
class CyclesRepository {
  CyclesRepository(this._dio);

  final Dio _dio;

  /// Do mais recente ao mais antigo (a lista vem sem paginação: uma safra por ciclo da cultura).
  Future<List<Cycle>> ofField(int fieldId) async {
    final response = await _dio.get<dynamic>('/fields/$fieldId/cycles');
    final data = response.data;
    final list = data is List ? data : (data is Map ? data['content'] : null);
    return (list as List? ?? const []).whereType<Map<String, dynamic>>().map(Cycle.fromJson).toList();
  }

  Future<Cycle> start(int fieldId) async {
    final response = await _dio.post<Map<String, dynamic>>('/fields/$fieldId/cycles');
    return Cycle.fromJson(response.data!);
  }

  Future<Cycle> finish(int cycleId) async {
    final response = await _dio.put<Map<String, dynamic>>('/cycles/$cycleId/finalize');
    return Cycle.fromJson(response.data!);
  }
}
