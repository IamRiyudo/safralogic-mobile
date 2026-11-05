import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/data/paged_list.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../common/user_error.dart';
import '../soil/local_report.dart';
import 'calculator_inputs.dart';
import 'calculator_method.dart';
import 'calculator_reading.dart';
import 'engine/enums/agronomic_method.dart';
import 'engine/service/soil_diagnosis_planner.dart' show describeLayer;
import 'local_calculator.dart';

/// Um cálculo gravado no histórico do talhão (`CalculoAgronomico` do web).
class SavedCalculation {
  const SavedCalculation({
    required this.id,
    required this.method,
    required this.result,
    required this.createdAt,
    this.formula,
    this.source,
    this.reportOrigin,
    this.automatic = false,
  });

  factory SavedCalculation.fromJson(Map<String, dynamic> json) => SavedCalculation(
        id: (json['id'] as num).toInt(),
        method: (json['method'] ?? '') as String,
        result: ((json['result'] as Map?) ?? const {}).cast<String, dynamic>(),
        createdAt: DateTime.tryParse((json['createdAt'] ?? '') as String)?.toLocal(),
        formula: json['formula'] as String?,
        source: json['source'] as String?,
        reportOrigin: json['reportOrigin'] as String?,
        automatic: (json['generatedAutomatically'] as bool?) ?? false,
      );

  final int id;

  /// Código do backend, como `LIMING_SMP_INDEX`.
  final String method;
  final Map<String, dynamic> result;
  final DateTime? createdAt;
  final String? formula;
  final String? source;
  final String? reportOrigin;
  final bool automatic;

  String get methodLabel => savedMethodLabels[method] ?? method;
}

/// Região de manual da UF e os métodos de calagem que ela indica.
class RegionInfo {
  const RegionInfo({this.limingMethods = const [], this.gypsumMethod});

  factory RegionInfo.fromJson(Map<String, dynamic> json) {
    final accepted = json['acceptedLimingMethods'];
    final single = json['limingMethod'];
    return RegionInfo(
      limingMethods: accepted is List && accepted.isNotEmpty
          ? accepted.whereType<String>().toList()
          : [if (single is String) single],
      gypsumMethod: json['gypsumMethod'] as String?,
    );
  }

  /// O padrão da região primeiro (MG indica dois).
  final List<String> limingMethods;
  final String? gypsumMethod;

  /// Teclas de calagem que o manual da região indica.
  List<CalcMethod> get suggested => [
        for (final code in limingMethods)
          for (final m in CalcMethod.values)
            if (m.regionCode == code) m,
      ];
}

/// Uma linha de lista do backend com código e rótulo (culturas do Quadro 8.1 e
/// do Boletim 100).
class CropOption {
  const CropOption({required this.code, required this.label, this.group, this.maxAluminumSaturation, this.requiredCalciumMagnesium});

  factory CropOption.fromJson(Map<String, dynamic> json) => CropOption(
        code: (json['code'] ?? '') as String,
        label: (json['label'] ?? '') as String,
        group: json['group'] as String?,
        maxAluminumSaturation: json['maxAluminumSaturation']?.toString(),
        requiredCalciumMagnesium: json['requiredCalciumMagnesium']?.toString(),
      );

  final String code;
  final String label;
  final String? group;
  final String? maxAluminumSaturation;
  final String? requiredCalciumMagnesium;
}

/// A calculadora do talhão: calcula no aparelho, instantâneo e sem sinal. Salvar
/// grava o cálculo no histórico do aparelho e sobe pela fila só com a entrada: o
/// servidor recalcula e o valor dele é o oficial.
class CalculatorRepository {
  CalculatorRepository({
    required this._local,
    required this._dio,
    this._calculator = const LocalCalculator(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _report = LocalReport(_local);

  /// Repositório do app aberto.
  factory CalculatorRepository.of(BuildContext context) {
    final scope = AppScope.of(context);
    return CalculatorRepository(local: scope.local, dio: scope.api.dio);
  }

  final LocalData _local;
  final Dio _dio;
  final LocalCalculator _calculator;
  final DateTime Function() _clock;
  final LocalReport _report;

  /// Avisa quando algo mudou no aparelho, por edição ou por dado que desceu.
  Stream<void> get changes => _local.changes;

  /// Cálculo efêmero, para a prévia ao vivo.
  Future<Map<String, dynamic>> calculate(CalcMethod method, Map<String, dynamic> body, {bool boletim100 = false}) =>
      _calculator.calculate(method, body, boletim100: boletim100);

  /// Grava no histórico do aparelho e na fila; o app nunca envia o resultado,
  /// só a entrada, e o servidor recalcula.
  ///
  /// [soilAnalysisLayerId] diz de que camada de laudo vieram os teores (o
  /// documento do cálculo registra a origem); teores digitados vão sem ele.
  /// [clientRequestId] é gerado uma vez por gravação: reenviar a mesma chave
  /// devolve o cálculo já gravado, em vez de duplicar.
  Future<SavedCalculation> save(
    int fieldId,
    CalcMethod method,
    Map<String, dynamic> body, {
    bool boletim100 = false,
    int? soilAnalysisLayerId,
    String? clientRequestId,
  }) async {
    final result = await calculate(method, body, boletim100: boletim100);
    final code = _agronomicMethod(method, boletim100);
    final key = clientRequestId ?? newUuid();
    final query = [
      'clientRequestId=$key',
      if (soilAnalysisLayerId != null) 'soilAnalysisLayerId=${await _local.refOf('soil-analysis-layers', soilAnalysisLayerId)}',
    ].join('&');
    final saved = await _local.create(
      'soil-calculations',
      parentId: fieldId,
      data: {
        'fieldId': fieldId,
        'cycleId': null,
        'method': code.code,
        'methodName': code.methodName,
        'formula': code.formula,
        'source': code.source,
        'input': body,
        'result': {...result}..remove('method'),
        'assumptions': code.assumptions,
        'reportOrigin': soilAnalysisLayerId == null ? null : await _reportOrigin(soilAnalysisLayerId),
        'generatedAutomatically': false,
        'createdAt': _clock().toIso8601String(),
      },
      request: SyncRequest(
        method: 'POST',
        path: '/fields/${await _local.refOf('fields', fieldId)}/agro-calculations/${method.path(boletim100: boletim100)}?$query',
        body: body,
      ),
    );
    return SavedCalculation.fromJson(saved);
  }

  /// Uma página do histórico (20 por página, do mais recente ao mais antigo).
  Future<PageResult<SavedCalculation>> history(int fieldId, int page, {int size = 20}) async {
    final result = await _local.page(
      'soil-calculations',
      page: page,
      size: size,
      parentId: fieldId,
      order: LocalOrder.newestFirst,
    );
    return PageResult(
      items: result.items.map(SavedCalculation.fromJson).toList(),
      totalElements: result.totalElements,
      pageNumber: result.pageNumber,
      isLast: result.isLast,
    );
  }

  /// Exclusão definitiva no servidor; aqui some do histórico na hora.
  Future<void> delete(int id) async {
    await _local.delete(
      'soil-calculations',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/agro-calculations/${await _local.refOf('soil-calculations', id)}',
      ),
    );
  }

  /// O PDF do cálculo é montado no servidor (o PDF local é a Onda 6).
  Future<Uint8List> pdf(int id) async {
    if (id < 0) {
      throw userError('Este cálculo ainda não foi enviado ao servidor. O PDF sai depois que ele subir, com sinal.');
    }
    return _bytes('/reports/soil-calculations/$id/pdf', 'O PDF da recomendação é gerado no servidor e precisa de sinal. Tente de novo quando houver conexão.');
  }

  /// O CSV do talhão é montado no servidor enquanto o aparelho não monta o
  /// documento de cada cálculo (ver `engine/document/soil_calculation_csv.dart`).
  Future<Uint8List> csv(int fieldId) async => _bytes(
    '/reports/fields/${await _local.refOf('fields', fieldId)}/soil-calculations/csv',
    'O CSV do histórico é gerado no servidor e precisa de sinal. Tente de novo quando houver conexão.',
  );

  Future<Uint8List> _bytes(String path, String offlineMessage) async {
    try {
      final response = await _dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (e) {
      if (isNetworkError(e)) throw userError(offlineMessage);
      rethrow;
    }
  }

  Future<RegionInfo> region(String uf) => _calculator.region(uf);

  Future<CropSuggestion> cropDefaults(String? uf, String? crop) => _calculator.cropDefaults(uf, crop);

  /// Quadro 8.1 da 5ª Aproximação (mt, X e Ve por cultura).
  Future<List<CropOption>> limingCrops() => _calculator.limingCrops();

  /// Culturas com limite próprio de alumínio no Boletim 100; a primeira é o critério geral.
  Future<List<CropOption>> gypsumCrops() => _calculator.gypsumCrops();

  /// Se o servidor já recalculou o cálculo [localId] (o id de antes de subir) e o
  /// resultado oficial difere do que a tela mostrou. Sem diferença, ou antes de
  /// subir, devolve nada.
  Future<Recalculation?> recalculation(int localId, {required String shownValue, required String shownUnit}) async {
    if (localId >= 0) return null;
    final json = await _local.byId('soil-calculations', localId);
    if (json == null || (json['id'] as num?) == null || (json['id'] as num) < 0) return null;
    final official = SavedCalculation.fromJson(json);
    final summary = savedSummary(official.method, official.result);
    if (summary.value == shownValue && summary.unit == shownUnit) return null;
    return Recalculation(official: official, shown: '$shownValue $shownUnit', now: '${summary.value} ${summary.unit}');
  }

  /// Se o servidor já confirmou o cálculo [localId] (o id de antes de subir).
  Future<bool> isConfirmed(int localId) async {
    final json = await _local.byId('soil-calculations', localId);
    final id = json?['id'];
    return id is num && id >= 0;
  }

  AgronomicMethod _agronomicMethod(CalcMethod method, bool boletim100) => switch (method) {
    CalcMethod.indices => AgronomicMethod.soilFertilityIndices,
    CalcMethod.balance => AgronomicMethod.cationBalance,
    CalcMethod.limingBase => AgronomicMethod.limingBaseSaturation,
    CalcMethod.limingSmp => AgronomicMethod.limingSmpIndex,
    CalcMethod.limingMg => AgronomicMethod.limingAluminumCalciumMagnesium,
    CalcMethod.gypsum => boletim100 ? AgronomicMethod.gypsumBoletim100 : AgronomicMethod.gypsumClayContent,
  };

  /// De onde vieram os teores, como o documento do cálculo imprime
  /// (`SoilReportOrigin.description`).
  Future<String?> _reportOrigin(int layerId) async {
    final layer = await _local.byId('soil-analysis-layers', layerId);
    if (layer == null) return null;
    final analysis = await _report.analysis(layer['analysisId'] as int);
    if (analysis == null) return null;
    final lab = analysis['labName'] as String?;
    final text = StringBuffer(analysis['fileName'] as String? ?? 'laudo.pdf');
    if (lab != null && lab.trim().isNotEmpty) text.write(', $lab');
    text.write(', ${describeLayer(layer['depthFromCm'] as int?, layer['depthToCm'] as int?, layer['sampleLabel'] as String?, layer['rowIndex'] as int?)}');
    if (layer['consistencyStatus'] == 'DIVERGENT' || layer['consistencyStatus'] == 'OUT_OF_RANGE') {
      text.write(', teores não conferidos pelos índices do laudo');
    }
    return text.toString();
  }
}

/// O servidor recalculou o cálculo salvo e o valor oficial é outro.
class Recalculation {
  const Recalculation({required this.official, required this.shown, required this.now});

  /// O cálculo como o servidor gravou.
  final SavedCalculation official;

  /// O que a tela tinha mostrado e o valor oficial, com a unidade.
  final String shown;
  final String now;

  /// "Recalculado no servidor: era X, ficou Y".
  String get message => 'Recalculado no servidor: era $shown, ficou $now';
}

/// O backend serializa `Page` com `VIA_DTO` (`@EnableSpringDataWebSupport` em
/// `SafraLogicBackendApplication`): os totais vêm dentro de `page`
/// (`{content, page: {number, totalPages, totalElements}}`). O `PageResult.fromJson`
/// do núcleo só lê o formato antigo, no topo, e com ele a lista pensaria que tem
/// uma página só; aqui se aceitam os dois.
PageResult<SavedCalculation> parseHistoryPage(Map<String, dynamic> json) {
  final meta = json['page'] is Map ? (json['page'] as Map).cast<String, dynamic>() : json;
  final content = ((json['content'] as List?) ?? const []).whereType<Map>();
  final number = (meta['number'] as num?)?.toInt() ?? 0;
  final totalPages = (meta['totalPages'] as num?)?.toInt() ?? 1;
  final items = [for (final m in content) SavedCalculation.fromJson(m.cast<String, dynamic>())];
  return PageResult(
    items: items,
    totalElements: (meta['totalElements'] as num?)?.toInt() ?? items.length,
    pageNumber: number,
    isLast: number + 1 >= totalPages,
  );
}
