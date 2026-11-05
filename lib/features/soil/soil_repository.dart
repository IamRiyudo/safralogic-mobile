import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import '../pdf/pdf_download.dart';
import 'soil_models.dart';

/// Laudos de análise de solo de um talhão.
class SoilRepository {
  SoilRepository(this._dio);

  final Dio _dio;

  /// Teto de negócio do backend (`SoilAnalysisPdfValidator.MAX_BYTES`).
  static const maxBytes = 15 * 1024 * 1024;

  /// Uma página, do mais recente ao mais antigo, 20 por vez.
  Future<PageResult<SoilAnalysis>> page(int fieldId, int page, {int size = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/fields/$fieldId/soil-analyses',
      queryParameters: {'page': page, 'size': size, 'sort': 'createdAt,desc'},
    );
    return PageResult.fromJson(response.data ?? const {}, SoilAnalysis.fromJson);
  }

  /// Envia o PDF. O backend só aceita `application/pdf` (confere o tipo e a
  /// assinatura `%PDF`), então imagem não passa.
  Future<SoilAnalysis> upload(int fieldId, Uint8List bytes, String fileName) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/fields/$fieldId/soil-analyses',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: fileName, contentType: DioMediaType('application', 'pdf')),
      }),
      options: Options(sendTimeout: const Duration(minutes: 2), receiveTimeout: const Duration(minutes: 2)),
    );
    return SoilAnalysis.fromJson(response.data!);
  }

  Future<void> delete(int analysisId) => _dio.delete<void>('/soil-analyses/$analysisId');

  Future<Uint8List> pdf(SoilAnalysis analysis) => downloadBytes(_dio, '/soil-analyses/pdf/${analysis.objectKey}');

  Future<SoilDiagnosis> diagnose(int analysisId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/soil-analyses/$analysisId/diagnosis',
      options: Options(receiveTimeout: const Duration(minutes: 2)),
    );
    return SoilDiagnosis.fromJson(response.data ?? const {});
  }
}
