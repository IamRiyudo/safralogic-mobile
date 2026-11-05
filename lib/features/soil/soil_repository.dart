import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/data/paged_list.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../calculator/local_calculator.dart';
import '../common/user_error.dart';
import '../pdf/pdf_download.dart';
import 'local_report.dart';
import 'soil_files.dart';
import 'soil_models.dart';

/// Laudos de análise de solo de um talhão: a lista, o PDF e o diagnóstico vêm do
/// aparelho. Enviar e excluir gravam aqui e sobem pela fila.
class SoilRepository {
  SoilRepository({
    required this._local,
    required this._dio,
    required this._files,
    this._calculator = const LocalCalculator(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _report = LocalReport(_local);

  /// Repositório do app aberto: banco, API e pasta da conta.
  factory SoilRepository.of(BuildContext context) {
    final scope = AppScope.of(context);
    return SoilRepository(
      local: scope.local,
      dio: scope.api.dio,
      files: SoilFiles.ofAccount(() => scope.auth.accountId!),
    );
  }

  final LocalData _local;
  final Dio _dio;
  final SoilFiles _files;
  final LocalCalculator _calculator;
  final DateTime Function() _clock;
  final LocalReport _report;

  /// Teto de negócio do backend (`SoilAnalysisPdfValidator.MAX_BYTES`).
  static const maxBytes = 15 * 1024 * 1024;

  /// Tipo do arquivo da fila para o diagnóstico: a resposta do servidor
  /// (`generated` e `pending`) não é o laudo e não pode substituí-lo.
  static const diagnoseKind = 'diagnose';

  /// Avisa quando algo mudou no aparelho, por edição ou por dado que desceu.
  Stream<void> get changes => _local.changes;

  /// Por que este PDF não pode ser enviado, ou nada se estiver certo. O servidor
  /// confere de novo (tipo, 15 MB e a assinatura `%PDF`, com BOM aceito).
  static String? validate(String fileName, Uint8List bytes) {
    if (!fileName.toLowerCase().endsWith('.pdf')) {
      return 'Esse arquivo não é PDF. Escolha o PDF do laudo que o laboratório enviou.';
    }
    if (bytes.length > maxBytes) {
      return 'O arquivo passa de 15 MB. Envie o PDF do laboratório sem imagens extras.';
    }
    if (!_hasPdfSignature(bytes)) {
      return 'O arquivo não é um PDF válido. Escolha o PDF do laudo que o laboratório enviou.';
    }
    return null;
  }

  static bool _hasPdfSignature(Uint8List bytes) {
    const bom = [0xEF, 0xBB, 0xBF];
    const signature = [0x25, 0x50, 0x44, 0x46];
    final start = bytes.length >= 3 && bytes[0] == bom[0] && bytes[1] == bom[1] && bytes[2] == bom[2] ? 3 : 0;
    if (bytes.length < start + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[start + i] != signature[i]) return false;
    }
    return true;
  }

  /// Uma página, do mais recente ao mais antigo, 20 por vez.
  Future<PageResult<SoilAnalysis>> page(int fieldId, int page, {int size = 20}) async {
    final result = await _local.page(
      'soil-analyses',
      page: page,
      size: size,
      parentId: fieldId,
      order: LocalOrder.newestFirst,
    );
    return PageResult(
      items: result.items.map(SoilAnalysis.fromJson).toList(),
      totalElements: result.totalElements,
      pageNumber: result.pageNumber,
      isLast: result.isLast,
    );
  }

  /// Guarda o PDF no aparelho e põe o envio na fila. A leitura por IA só começa
  /// depois que o laudo sobe. [clientRequestId] é gerado uma vez por envio:
  /// reenviar a mesma chave devolve o laudo já criado, sem outra leitura.
  Future<SoilAnalysis> upload(int fieldId, Uint8List bytes, String fileName, {String? clientRequestId}) async {
    final problem = validate(fileName, bytes);
    if (problem != null) throw userError(problem);
    final file = await _files.copyIn(bytes, fileName);
    final saved = await _local.create(
      'soil-analyses',
      parentId: fieldId,
      data: {
        'fieldId': fieldId,
        'fileName': fileName,
        'objectKey': '',
        'extractionStatus': null,
        'labName': null,
        'reviewedAt': null,
        'createdAt': _clock().toIso8601String(),
        'localPdfPath': file.path,
      },
      request: SyncRequest(
        method: 'POST',
        path: '/fields/${await _local.refOf('fields', fieldId)}/soil-analyses',
        body: {'clientRequestId': clientRequestId ?? newUuid()},
        filePath: file.path,
      ),
    );
    return SoilAnalysis.fromJson(saved);
  }

  /// O servidor apaga o PDF e as camadas; aqui some da lista na hora. Laudo que
  /// nunca subiu sai sem chamar o servidor.
  Future<void> delete(SoilAnalysis analysis) async {
    await _local.delete(
      'soil-analyses',
      analysis.id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/soil-analyses/${await _local.refOf('soil-analyses', analysis.id)}',
      ),
    );
    await _files.removeUpload(analysis.localPdfPath);
    if (analysis.objectKey.isNotEmpty) await _files.forget(analysis.objectKey);
  }

  /// O PDF do laudo: o que foi escolhido neste aparelho, o já baixado ou, com
  /// sinal, o do servidor (que fica guardado para a próxima vez).
  Future<Uint8List> pdf(SoilAnalysis analysis) async {
    final pending = analysis.localPdfPath;
    if (analysis.waitingUpload && pending != null) return _readUpload(pending);
    if (analysis.objectKey.isNotEmpty) {
      final cached = await _files.cached(analysis.objectKey);
      if (cached != null) return cached;
    }
    if (analysis.objectKey.isEmpty) {
      throw userError('O PDF deste laudo ainda não está neste aparelho. Abra-o com sinal uma vez.');
    }
    try {
      final bytes = await downloadBytes(_dio, '/soil-analyses/pdf/${analysis.objectKey}');
      await _files.cache(analysis.objectKey, bytes);
      return bytes;
    } on DioException catch (e) {
      if (!isNetworkError(e)) rethrow;
      throw userError(
        'Este PDF ainda não foi baixado neste aparelho e não há sinal para baixar. Abra-o com sinal uma vez e ele fica guardado.',
      );
    }
  }

  Future<Uint8List> _readUpload(String path) async {
    try {
      return await _files.readUpload(path);
    } on Exception {
      throw userError('Não foi possível ler o PDF guardado neste aparelho. Envie o laudo de novo.');
    }
  }

  /// O que calcular em cada camada do laudo, feito aqui com as camadas do
  /// aparelho (sem IA). A gravação no histórico é do servidor: o pedido fica na
  /// fila e troca os cálculos automáticos deste laudo quando sobe.
  Future<SoilDiagnosis> diagnose(int analysisId) async {
    final analysis = await _report.analysis(analysisId);
    if (analysis == null) throw userError('Laudo não encontrado neste aparelho.');
    final layers = await _report.layers(analysisId);
    if (layers.isEmpty) {
      throw userError('Este laudo ainda não tem camadas lidas neste aparelho. Aguarde a leitura e sincronize.');
    }
    final plan = await _calculator.diagnose(await _report.diagnosisInput(analysis, layers));
    await _local.enqueue(
      'soil-analyses',
      analysisId,
      kind: diagnoseKind,
      request: SyncRequest(
        method: 'POST',
        path: '/soil-analyses/${await _local.refOf('soil-analyses', analysisId)}/diagnosis',
      ),
    );
    return SoilDiagnosis.fromJson(plan);
  }
}
