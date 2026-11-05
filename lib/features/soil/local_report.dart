import '../../core/sync/engine/local_data.dart';

/// Laudo, camadas e talhões como estão no aparelho, e a montagem das entradas
/// da calculadora local a partir deles. É a parte que o servidor faz lendo o
/// banco (`InterpretSoilLayerService`, `GenerateSoilDiagnosisService`): aqui as
/// regras agronômicas seguem no `LocalCalculator`; esta classe só junta os dados.
class LocalReport {
  const LocalReport(this._local);

  final LocalData _local;

  Future<Map<String, dynamic>?> analysis(int id) => _local.byId('soil-analyses', id);

  /// Camadas do laudo na ordem em que o laudo as imprime.
  Future<List<Map<String, dynamic>>> layers(int analysisId) async {
    final all = await _local.all('soil-analysis-layers', parentId: analysisId);
    all.sort((a, b) => _int(a['rowIndex']).compareTo(_int(b['rowIndex'])));
    return all;
  }

  /// A entrada de `interpretation` e `fertilization` de uma camada: região (UF
  /// da fazenda), cultura do talhão da amostra e os teores lidos.
  Future<Map<String, dynamic>> interpretationInput(
    Map<String, dynamic> analysis,
    Map<String, dynamic> layer,
    List<Map<String, dynamic>> layers,
  ) async {
    final sampleFieldId = sampleField(analysis, layer, isMultiSample(layers));
    final reportField = await _local.byId('fields', analysis['fieldId'] as int);
    final farm = reportField == null ? null : await _local.byId('farms', reportField['farmId'] as int);
    final cropField = sampleFieldId == null
        ? null
        : sampleFieldId == analysis['fieldId']
        ? reportField
        : await _local.byId('fields', sampleFieldId);
    return layerInput(layer, layers, uf: farm?['state'] as String?, crop: cropField?['currentCrop'] as String?);
  }

  /// A entrada de `diagnosis`: o laudo, as camadas e os talhões das amostras.
  Future<Map<String, dynamic>> diagnosisInput(Map<String, dynamic> analysis, List<Map<String, dynamic>> layers) async {
    final multi = isMultiSample(layers);
    final ids = <int>{
      for (final layer in layers) ?sampleField(analysis, layer, multi),
    };
    final fields = <String, dynamic>{};
    for (final id in ids) {
      final field = await _local.byId('fields', id);
      if (field == null) continue;
      final farm = await _local.byId('farms', field['farmId'] as int);
      fields['$id'] = {'area': field['area'], 'crop': field['currentCrop'], 'uf': farm?['state']};
    }
    return {
      'report': {'fieldId': analysis['fieldId']},
      'layers': layers,
      'fields': fields,
    };
  }

  /// Várias linhas sem profundidade: são amostras, não camadas de um ponto
  /// (`SampleField.isMultiSample`).
  static bool isMultiSample(List<Map<String, dynamic>> layers) =>
      layers.length > 1 && layers.any((l) => l['depthFromCm'] == null);

  /// De que talhão é a amostra: o da ligação feita na revisão; sem ligação, o do
  /// laudo, salvo em laudo de várias amostras (`SampleField.of`).
  static int? sampleField(Map<String, dynamic> analysis, Map<String, dynamic> layer, bool multiSample) {
    final linked = layer['fieldId'];
    if (linked is int) return linked;
    return multiSample ? null : analysis['fieldId'] as int?;
  }

  /// A camada na forma de `SoilInterpretationRequest`, como o
  /// `InterpretSoilLayerService.analyze` a monta.
  static Map<String, dynamic> layerInput(
    Map<String, dynamic> layer,
    List<Map<String, dynamic>> layers, {
    required String? uf,
    required String? crop,
  }) {
    return {
      'uf': uf,
      'depthFromCm': layer['depthFromCm'],
      'crop': crop,
      'calcium': layer['calcium'],
      'magnesium': layer['magnesium'],
      'potassium': layer['potassium'],
      'sodium': layer['sodium'],
      'aluminum': layer['aluminum'],
      'potentialAcidity': layer['potentialAcidity'],
      'printed': _printed(layer),
      'extended': {
        'clayPercent': layer['clayPercent'],
        'phosphorus': layer['phosphorus'],
        'phosphorusMethod': layer['phosphorusMethod'],
        'potassiumMethod': layer['potassiumMethod'],
        'organicMatter': layer['organicMatter'],
        'organicMatterUnit': layer['organicMatterUnit'],
        'sulfur': layer['sulfur'],
        'subsoilSulfur': _subsoilSulfur(layer, layers),
        'boron': layer['boron'],
        'copper': layer['copper'],
        'iron': layer['iron'],
        'manganese': layer['manganese'],
        'zinc': layer['zinc'],
      },
    };
  }

  /// Os teores de Ca, Mg e K como o laudo imprime, quando a unidade é de carga ou massa.
  static Map<String, dynamic> _printed(Map<String, dynamic> layer) {
    const attributes = {'CALCIUM', 'MAGNESIUM', 'POTASSIUM'};
    const units = {'CMOLC_DM3', 'MMOLC_DM3', 'MG_DM3'};
    final printed = <String, dynamic>{};
    for (final reading in (layer['readings'] as List? ?? const []).whereType<Map>()) {
      final field = reading['field'];
      if (attributes.contains(field) && units.contains(reading['unit']) && reading['value'] != null) {
        printed[field as String] = {'value': reading['value'], 'unit': reading['unit']};
      }
    }
    return printed;
  }

  /// Só para a camada de 0-20 cm: o S da de 20-40 cm da mesma amostra.
  static Object? _subsoilSulfur(Map<String, dynamic> layer, List<Map<String, dynamic>> layers) {
    if (!_isDepth(layer, 0, 20)) return null;
    for (final other in layers) {
      if (_isDepth(other, 20, 40) && other['sampleLabel'] == layer['sampleLabel'] && other['sulfur'] != null) {
        return other['sulfur'];
      }
    }
    return null;
  }

  static bool _isDepth(Map<String, dynamic> layer, int from, int to) =>
      layer['depthFromCm'] == from && layer['depthToCm'] == to;

  static int _int(Object? value) => value is num ? value.toInt() : 0;
}
