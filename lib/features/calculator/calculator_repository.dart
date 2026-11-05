import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import 'calculator_inputs.dart';
import 'calculator_method.dart';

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

/// Acesso à API da calculadora. Toda a regra agronômica mora no backend: aqui só
/// vão a entrada montada e voltam o resultado e o histórico.
class CalculatorRepository {
  CalculatorRepository(this._dio);

  final Dio _dio;

  /// Cálculo efêmero, para a prévia ao vivo.
  Future<Map<String, dynamic>> calculate(CalcMethod method, Map<String, dynamic> body,
      {bool boletim100 = false}) async {
    final response = await _dio.post<dynamic>(method.calculatePath(boletim100: boletim100), data: body);
    return (response.data as Map).cast<String, dynamic>();
  }

  /// Grava no histórico; o backend recalcula a partir da entrada, o app nunca
  /// envia o resultado.
  ///
  /// [soilAnalysisLayerId] diz de que camada de laudo vieram os teores (o
  /// documento do cálculo registra a origem); teores digitados vão sem ele.
  Future<SavedCalculation> save(int fieldId, CalcMethod method, Map<String, dynamic> body,
      {bool boletim100 = false, int? soilAnalysisLayerId}) async {
    final response = await _dio.post<dynamic>(
      method.savePath(fieldId, boletim100: boletim100),
      data: body,
      queryParameters: soilAnalysisLayerId == null ? null : {'soilAnalysisLayerId': soilAnalysisLayerId},
    );
    return SavedCalculation.fromJson((response.data as Map).cast<String, dynamic>());
  }

  /// Uma página do histórico (20 por página, do mais recente ao mais antigo).
  Future<PageResult<SavedCalculation>> history(int fieldId, int page, {int size = 20}) async {
    final response = await _dio.get<dynamic>(
      '/fields/$fieldId/agro-calculations',
      queryParameters: {'page': page, 'size': size},
    );
    return parseHistoryPage((response.data as Map).cast<String, dynamic>());
  }

  Future<void> delete(int id) async {
    await _dio.delete<dynamic>('/agro-calculations/$id');
  }

  Future<Uint8List> pdf(int id) => _bytes('/reports/soil-calculations/$id/pdf');

  Future<Uint8List> csv(int fieldId) => _bytes('/reports/fields/$fieldId/soil-calculations/csv');

  Future<Uint8List> _bytes(String path) async {
    final response = await _dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(response.data ?? const []);
  }

  Future<RegionInfo> region(String uf) async {
    final response = await _dio.get<dynamic>('/agro-calculations/regions/${Uri.encodeComponent(uf)}');
    return RegionInfo.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CropSuggestion> cropDefaults(String? uf, String? crop) async {
    final response = await _dio.get<dynamic>('/agro-calculations/crop-defaults', queryParameters: {
      if (uf != null && uf.isNotEmpty) 'uf': uf,
      if (crop != null && crop.isNotEmpty) 'crop': crop,
    });
    return CropSuggestion.fromJson((response.data as Map).cast<String, dynamic>());
  }

  /// Quadro 8.1 da 5ª Aproximação (mt, X e Ve por cultura).
  Future<List<CropOption>> limingCrops() => _options('/agro-calculations/liming-crops');

  /// Culturas com limite próprio de alumínio no Boletim 100; a primeira é o critério geral.
  Future<List<CropOption>> gypsumCrops() => _options('/agro-calculations/gypsum-boletim-100-crops');

  Future<List<CropOption>> _options(String path) async {
    final response = await _dio.get<dynamic>(path);
    final data = response.data;
    return [
      if (data is List)
        for (final item in data.whereType<Map>()) CropOption.fromJson(item.cast<String, dynamic>()),
    ];
  }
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
