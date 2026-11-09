import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import 'report_models.dart';

/// O PDF ainda não existe: o pedido está na fila do aparelho ou o servidor ainda
/// o está gerando.
class ReportNotReadyException implements Exception {
  const ReportNotReadyException({this.queued = false});

  /// Ainda não subiu: falta sinal, não falta o servidor terminar.
  final bool queued;
}

/// O servidor não conseguiu gerar o PDF; [failure] diz por quê, quando se sabe.
class ReportFailedException implements Exception {
  const ReportFailedException(this.failure);

  final ReportFailure? failure;
}

/// O PDF não está guardado no aparelho e não há sinal para baixá-lo.
class ReportNotCachedException implements Exception {
  const ReportNotCachedException();
}

/// Relatórios do aparelho. A lista e o pedido de geração passam pelo banco local
/// (o pedido sobe quando houver sinal); o servidor responde 202 e monta o PDF, com
/// ou sem IA, em segundo plano. A situação nova desce pela sincronização. O PDF já
/// baixado fica na pasta da conta e abre sem sinal.
class ReportsRepository {
  ReportsRepository({
    required this._local,
    required this._dio,
    Future<Directory> Function()? cacheDir,
  }) : _cacheDir = cacheDir ?? getTemporaryDirectory;

  /// Guarda os PDFs na pasta da conta aberta, que sai junto com a conta.
  factory ReportsRepository.of(AppScope scope) {
    return ReportsRepository(
      local: scope.local,
      dio: scope.api.dio,
      cacheDir: () async => await scope.folder?.current() ?? await getTemporaryDirectory(),
    );
  }

  static const pageSize = 20;
  static const _entity = 'reports';

  final LocalData _local;
  final Dio _dio;
  final Future<Directory> Function() _cacheDir;

  /// Uma página do histórico, do mais recente ao mais antigo.
  Future<PageResult<Report>> listPage(int page) async {
    final result = await _local.page(
      _entity,
      page: page,
      size: pageSize,
      order: LocalOrder.newestFirst,
    );
    return PageResult(
      items: result.items.map(Report.fromJson).toList(),
      totalElements: result.totalElements,
      pageNumber: result.pageNumber,
      isLast: result.isLast,
    );
  }

  /// Registra o pedido de relatório: aparece na lista na hora, como "na fila", e o
  /// servidor monta o PDF quando o pedido subir. [clientRequestId] é gerado uma
  /// vez por formulário: reenviar devolve o relatório já arquivado, sem refazer.
  Future<Report> requestGeneration({
    required int farmId,
    required int fieldId,
    int? cycleId,
    required ReportType type,
    bool useAi = false,
    String? observation,
    required String clientRequestId,
    DateTime? now,
  }) async {
    final note = observation?.trim();
    final moment = now ?? DateTime.now();
    final saved = await _local.create(
      _entity,
      data: {
        'farmId': farmId,
        'fieldId': fieldId,
        'cycleId': cycleId,
        'type': type.wire,
        'useAi': useAi,
        if (note != null && note.isNotEmpty) 'observation': note,
        'fileName': 'relatorio-${type.wire}-${_stamp(moment)}.pdf',
        'createdAt': moment.toIso8601String(),
      },
      request: SyncRequest(
        method: 'POST',
        path: '/reports/generate',
        body: {
          'farmId': await _local.refOf('farms', farmId),
          'fieldIds': [await _local.refOf('fields', fieldId)],
          'cycleId': cycleId == null ? null : await _local.refOf('cycles', cycleId),
          'type': type.wire,
          'useAi': useAi,
          if (note != null && note.isNotEmpty) 'observation': note,
          'clientRequestId': clientRequestId,
        },
      ),
    );
    return Report.fromJson(saved);
  }

  /// O mesmo pedido de um relatório que falhou, com outra chave: a antiga já é
  /// daquele relatório, e reenviá-la devolveria o que falhou.
  Future<Report> requestAgain(Report failed, {required String clientRequestId}) => requestGeneration(
        farmId: failed.farmId,
        fieldId: failed.fieldId,
        cycleId: failed.cycleId,
        type: failed.type,
        useAi: failed.useAi,
        observation: failed.observation,
        clientRequestId: clientRequestId,
      );

  static String _stamp(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// O PDF no aparelho, ou nada se ainda não foi baixado.
  Future<File?> cachedPdf(Report report) async {
    final id = await _serverIdOf(report);
    if (id == null) return null;
    final file = await _fileOf(id);
    return await file.exists() && await file.length() > 0 ? file : null;
  }

  /// Abre o PDF guardado ou o baixa com o token. O relatório não muda depois de
  /// gerado, então o arquivo existente vale para sempre. Lança
  /// [ReportNotReadyException] se o pedido ainda não subiu ou está em geração,
  /// [ReportFailedException] se a geração falhou e [ReportNotCachedException] se
  /// faltam o arquivo e o sinal.
  Future<File> downloadPdf(Report report) async {
    final id = await _serverIdOf(report);
    if (id == null) throw const ReportNotReadyException(queued: true);
    final file = await _fileOf(id);
    if (await file.exists() && await file.length() > 0) return file;
    // A tela pode ter o relatório de antes da última descida: vale o do aparelho.
    final current = await _currentOf(report, id);
    if (current.generating) throw const ReportNotReadyException();
    if (current.failed) throw ReportFailedException(current.failure);
    final Response<List<int>> response;
    try {
      response = await _dio.get<List<int>>(
        '/reports/$id/pdf',
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
    } on DioException catch (e) {
      if (_noSignal(e)) throw const ReportNotCachedException();
      // Mudou entre a lista e o toque: o 409 diz se ainda gera ou se falhou.
      if (e.response?.statusCode == 409) {
        throw _codeOf(e.response?.data) == 'REPORT_FAILED'
            ? const ReportFailedException(null)
            : const ReportNotReadyException();
      }
      rethrow;
    }
    await file.writeAsBytes(response.data ?? const [], flush: true);
    return file;
  }

  /// O corpo do erro chega em bytes, porque o pedido é de bytes.
  static String? _codeOf(Object? body) {
    try {
      final json = switch (body) {
        final List<int> bytes => jsonDecode(utf8.decode(bytes)),
        final other => other,
      };
      return json is Map ? json['code'] as String? : null;
    } on FormatException {
      return null;
    }
  }

  Future<Report> _currentOf(Report report, int serverId) async {
    final stored = await _local.byId(_entity, serverId);
    return stored == null ? report : Report.fromJson(stored);
  }

  static bool _noSignal(DioException e) =>
      e.type == DioExceptionType.connectionError ||
      e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.sendTimeout;

  /// O id do servidor. A tela pode estar aberta com o id de quando o pedido ainda
  /// estava na fila: o banco guarda o dado oficial depois da confirmação.
  Future<int?> _serverIdOf(Report report) async {
    if (report.id > 0) return report.id;
    final current = await _local.byId(_entity, report.id);
    final id = (current?['id'] as num?)?.toInt();
    return id != null && id > 0 ? id : null;
  }

  Future<File> _fileOf(int id) async {
    final dir = Directory('${(await _cacheDir()).path}/relatorios');
    await dir.create(recursive: true);
    return File('${dir.path}/$id.pdf');
  }

  /// Safras do talhão, do aparelho.
  Future<List<CycleInfo>> cyclesOf(int fieldId) async {
    final cycles = await _local.all('cycles', parentId: fieldId, order: LocalOrder.newestFirst);
    return cycles.map(CycleInfo.fromJson).toList();
  }

  /// Produtor da fazenda, ou nulo se não der para achar (a mensagem do envio
  /// então sai sem o nome).
  Future<ProducerContact?> producerOfFarm(int farmId) async {
    final farm = await _local.byId('farms', farmId);
    final producerId = (farm?['producerId'] as num?)?.toInt();
    if (producerId == null) return null;
    final producer = await _local.byId('producers', producerId);
    return producer == null ? null : ProducerContact.fromJson(producer);
  }
}
