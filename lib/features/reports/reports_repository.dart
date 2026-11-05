import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/storage/json_store.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import 'report_models.dart';

/// O relatório ainda está na fila: o PDF só existe depois que o servidor o gera.
class ReportNotReadyException implements Exception {
  const ReportNotReadyException();
}

/// O PDF não está guardado no aparelho e não há sinal para baixá-lo.
class ReportNotCachedException implements Exception {
  const ReportNotCachedException();
}

/// Relatórios do aparelho. A lista e o pedido de geração passam pelo banco local
/// (o pedido sobe quando houver sinal); a montagem do PDF, com ou sem IA, acontece
/// no servidor. O PDF já baixado fica na pasta da conta e abre sem sinal.
/// O servidor leva até 300 s gerando com IA; a folga cobre a ida e a volta.
const _generationWaitSeconds = 330;

class ReportsRepository {
  ReportsRepository({
    required this._local,
    required this._dio,
    Future<Directory> Function()? cacheDir,
  }) : _cacheDir = cacheDir ?? getTemporaryDirectory;

  /// Guarda os PDFs na pasta da conta aberta, que sai junto com a conta.
  factory ReportsRepository.of(AppScope scope) {
    final accountId = scope.auth.accountId;
    return ReportsRepository(
      local: scope.local,
      dio: scope.api.dio,
      cacheDir: () async {
        final folder = AccountFolder();
        if (accountId != null) folder.open(accountId);
        return await folder.current() ?? await getTemporaryDirectory();
      },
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
        waitSeconds: _generationWaitSeconds,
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
  /// [ReportNotReadyException] se o pedido ainda não subiu e
  /// [ReportNotCachedException] se faltam o arquivo e o sinal.
  Future<File> downloadPdf(Report report) async {
    final id = await _serverIdOf(report);
    if (id == null) throw const ReportNotReadyException();
    final file = await _fileOf(id);
    if (await file.exists() && await file.length() > 0) return file;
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
      rethrow;
    }
    await file.writeAsBytes(response.data ?? const [], flush: true);
    return file;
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
