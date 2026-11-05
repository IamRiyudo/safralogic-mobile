import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/data/paged_list.dart';
import 'report_models.dart';

/// Quanto o servidor leva, no máximo, para montar um relatório com IA
/// (`spring.http.client.read-timeout=300s`), mais folga de rede.
const reportGenerationTimeout = Duration(seconds: 330);

/// Fala com `/reports` do backend.
///
/// A lista usa `GET /reports/paged` (branch `feat/backend-para-o-app`). Enquanto
/// essa rota não está no servidor (404), cai para `GET /reports`, que devolve a
/// lista inteira (ou, depois, uma página): os dois formatos são aceitos e a
/// paginação de 20 em 20 vale nos dois, no cliente quando o servidor não pagina.
class ReportsRepository {
  ReportsRepository({required this._dio, Future<Directory> Function()? tempDir})
      : _tempDir = tempDir ?? getTemporaryDirectory;

  static const pageSize = 20;

  final Dio _dio;
  final Future<Directory> Function() _tempDir;

  bool _pagedRouteMissing = false;
  List<Report>? _wholeList;

  /// Uma página do histórico, do mais recente ao mais antigo.
  Future<PageResult<Report>> listPage(int page) async {
    if (!_pagedRouteMissing) {
      try {
        final response = await _dio.get<dynamic>(
          '/reports/paged',
          queryParameters: {'page': page, 'size': pageSize},
        );
        return _parse(response.data, page);
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (status != 404 && status != 405) rethrow;
        _pagedRouteMissing = true;
      }
    }
    if (page == 0) _wholeList = null;
    // Lista inteira já baixada: as páginas seguintes saem dela, sem outro pedido.
    final cached = _wholeList;
    if (page > 0 && cached != null) return _slice(cached, page);
    final response = await _dio.get<dynamic>(
      '/reports',
      queryParameters: {'page': page, 'size': pageSize},
    );
    return _parse(response.data, page);
  }

  PageResult<Report> _parse(Object? data, int page) {
    if (data is Map<String, dynamic>) {
      return PageResult.fromJson(data, Report.fromJson);
    }
    // Lista inteira: ordena e fatia aqui.
    final all = _wholeList ??= ((data as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Report.fromJson)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return _slice(all, page);
  }

  PageResult<Report> _slice(List<Report> all, int page) {
    final from = (page * pageSize).clamp(0, all.length);
    final to = (from + pageSize).clamp(0, all.length);
    return PageResult(
      items: all.sublist(from, to),
      totalElements: all.length,
      pageNumber: page,
      isLast: to >= all.length,
    );
  }

  /// Gera o relatório. Com IA a chamada pode levar até 5 minutos; [cancel]
  /// interrompe a espera (o servidor pode terminar mesmo assim).
  Future<Report> generate({
    required int farmId,
    required int fieldId,
    int? cycleId,
    required ReportType type,
    bool useAi = false,
    String? observation,
    CancelToken? cancel,
  }) async {
    final note = observation?.trim();
    final response = await _dio.post<Map<String, dynamic>>(
      '/reports/generate',
      data: {
        'farmId': farmId,
        'fieldIds': [fieldId],
        'cycleId': cycleId,
        'type': type.wire,
        'useAi': useAi,
        if (note != null && note.isNotEmpty) 'observation': note,
      },
      cancelToken: cancel,
      options: Options(
        receiveTimeout: reportGenerationTimeout,
        sendTimeout: const Duration(seconds: 30),
      ),
    );
    return Report.fromJson(response.data!);
  }

  /// Baixa o PDF com o token e guarda na pasta temporária do app. O arquivo
  /// existente com o mesmo id é reaproveitado, pois o relatório não muda.
  Future<File> downloadPdf(Report report) async {
    final dir = Directory('${(await _tempDir()).path}/relatorios');
    await dir.create(recursive: true);
    final file = File('${dir.path}/${report.id}.pdf');
    if (await file.exists() && await file.length() > 0) return file;
    final response = await _dio.get<List<int>>(
      '/reports/${report.id}/pdf',
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(seconds: 120),
      ),
    );
    await file.writeAsBytes(response.data ?? const [], flush: true);
    return file;
  }

  /// Safras do talhão (`GET /fields/{id}/cycles`, lista simples).
  Future<List<CycleInfo>> cyclesOf(int fieldId) async {
    final response = await _dio.get<dynamic>('/fields/$fieldId/cycles');
    final data = response.data;
    final list = data is Map<String, dynamic> ? data['content'] : data;
    return (list as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CycleInfo.fromJson)
        .toList();
  }

  /// Produtor da fazenda, ou nulo se não der para achar (a mensagem do envio
  /// então sai sem o nome).
  Future<ProducerContact?> producerOfFarm(int farmId) async {
    try {
      final farm = await _dio.get<Map<String, dynamic>>('/farms/$farmId');
      final producerId = (farm.data?['producerId'] as num?)?.toInt();
      if (producerId == null) return null;
      final producer = await _dio.get<Map<String, dynamic>>('/producers/$producerId');
      final data = producer.data;
      return data == null ? null : ProducerContact.fromJson(data);
    } on DioException {
      return null;
    }
  }
}
