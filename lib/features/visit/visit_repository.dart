import 'package:dio/dio.dart';

import '../agenda/models.dart';

/// Edição, finalização e exclusão de visita já enviada (online). A criação,
/// com fotos e sem sinal, fica na fila (`VisitQueue`).
class VisitRepository {
  VisitRepository(this._dio);

  final Dio _dio;

  /// `PUT /visits/{id}`: o objeto inteiro. O backend exige título, diagnóstico,
  /// atividades e próximas etapas preenchidos, e só aceita visita em aberto.
  /// [keptPhotoKeys] são as fotos que ficam; as ausentes são apagadas no servidor.
  Future<Visit> update(
    int id, {
    required String title,
    required String diagnostico,
    required String atividades,
    required String proximasEtapas,
    required List<DiagnosticItem> items,
    required List<String> keptPhotoKeys,
  }) async {
    final response = await _dio.put<Map<String, dynamic>>('/visits/$id', data: {
      'title': title,
      'diagnostico': diagnostico,
      'atividades': atividades,
      'proximasEtapas': proximasEtapas,
      'diagnosticItems': [for (final i in items) {'name': i.name, 'nivel': i.nivel}],
      'fotos': keptPhotoKeys,
    });
    return Visit.fromJson(response.data!);
  }

  Future<Visit> finalize(int id) async {
    final response = await _dio.put<Map<String, dynamic>>('/visits/$id/finalize');
    return Visit.fromJson(response.data!);
  }

  Future<void> delete(int id) => _dio.delete<void>('/visits/$id');

  /// Sobe uma foto nova (até 10 MB no servidor). Devolve a visita com as chaves
  /// de todas as fotos, para a próxima edição não apagar a que acabou de subir.
  Future<Visit> uploadPhoto(int id, String path) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/visits/$id/photos',
      data: FormData.fromMap({
        'file': await MultipartFile.fromFile(path, filename: path.split('/').last),
      }),
      options: Options(sendTimeout: const Duration(minutes: 2), receiveTimeout: const Duration(minutes: 2)),
    );
    return Visit.fromJson(response.data!);
  }
}
