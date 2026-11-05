import 'package:dio/dio.dart';

import '../agenda/models.dart';

/// Escrita de talhão em `/fields`. A leitura da agenda continua no
/// `AgendaRepository`, que guarda o snapshot para uso sem sinal.
class FieldRepository {
  FieldRepository({required this._dio});

  final Dio _dio;

  /// Na edição a fazenda não muda (`UpdateFieldRequest` não tem `farmId`).
  Future<Field> save({
    int? id,
    int? farmId,
    required String identification,
    required double area,
    required String soilType,
    String crop = '',
  }) async {
    final body = <String, Object?>{
      if (id == null) 'farmId': farmId,
      'identification': identification.trim(),
      'area': area,
      'soilType': soilType.trim(),
      if (crop.trim().isNotEmpty) 'currentCrop': crop.trim(),
    };
    final response = id == null
        ? await _dio.post<dynamic>('/fields', data: body)
        : await _dio.put<dynamic>('/fields/$id', data: body);
    return Field.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _dio.delete<void>('/fields/$id');
}
