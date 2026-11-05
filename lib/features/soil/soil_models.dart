/// Estado da leitura automática do laudo (`ExtractionStatus` do backend).
enum ExtractionState {
  pending('PENDING', 'Lendo'),
  extracted('EXTRACTED', 'A revisar'),
  reviewed('REVIEWED', 'Revisada'),
  failed('FAILED', 'Não lida');

  const ExtractionState(this.code, this.label);
  final String code;
  final String label;

  static ExtractionState? parse(Object? v) {
    for (final s in values) {
      if (s.code == v) return s;
    }
    return null;
  }

  /// Só laudo lido tem camadas para diagnosticar.
  bool get canDiagnose => this == extracted || this == reviewed;
}

/// Laudo de análise de solo enviado para um talhão (`SoilAnalysisResponse`).
class SoilAnalysis {
  const SoilAnalysis({
    required this.id,
    required this.fieldId,
    required this.fileName,
    required this.objectKey,
    required this.createdAt,
    this.state,
    this.labName,
    this.localPdfPath,
  });

  final int id;
  final int fieldId;
  final String fileName;
  final String objectKey;
  final DateTime createdAt;
  final ExtractionState? state;
  final String? labName;

  /// O PDF escolhido no aparelho, enquanto o laudo não subiu.
  final String? localPdfPath;

  /// Ainda só neste aparelho: a leitura por IA só acontece depois de enviar.
  bool get waitingUpload => id < 0;

  factory SoilAnalysis.fromJson(Map<String, dynamic> j) => SoilAnalysis(
        id: j['id'] as int,
        fieldId: j['fieldId'] as int,
        fileName: (j['fileName'] ?? 'laudo.pdf') as String,
        objectKey: (j['objectKey'] ?? '') as String,
        createdAt: DateTime.tryParse('${j['createdAt']}') ?? DateTime(1970),
        state: ExtractionState.parse(j['extractionStatus']),
        labName: j['labName'] as String?,
        localPdfPath: j['localPdfPath'] as String?,
      );
}

/// Método de cálculo gravado pelo diagnóstico, com o nome que a pessoa lê.
String calculationMethodLabel(String code) => switch (code) {
      'SOIL_FERTILITY_INDICES' => 'Índices do solo',
      'CATION_BALANCE' => 'Balanço de cátions',
      'LIMING_BASE_SATURATION' => 'Calagem (saturação por bases)',
      'LIMING_SMP_INDEX' => 'Calagem (índice SMP)',
      'LIMING_ALUMINUM_CALCIUM_MAGNESIUM' => 'Calagem (Al e Ca+Mg, 5ª Aproximação)',
      'GYPSUM_CLAY_CONTENT' => 'Gessagem (Circular Técnica 32)',
      'GYPSUM_BOLETIM_100' => 'Gessagem (Boletim 100, SP)',
      _ => code,
    };

/// Resultado de `POST /soil-analyses/{id}/diagnosis`: o que entrou no histórico
/// e o que ficou pendente, com o motivo.
class SoilDiagnosis {
  const SoilDiagnosis({required this.generated, required this.pending});

  final List<GeneratedCalculation> generated;
  final List<String> pending;

  factory SoilDiagnosis.fromJson(Map<String, dynamic> j) => SoilDiagnosis(
        generated: (j['generated'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GeneratedCalculation.fromJson)
            .toList(),
        pending: (j['pending'] as List? ?? const []).whereType<String>().toList(),
      );
}

class GeneratedCalculation {
  const GeneratedCalculation({required this.method, required this.calculationId, required this.layer});

  final String method;
  final int calculationId;
  final String layer;

  factory GeneratedCalculation.fromJson(Map<String, dynamic> j) => GeneratedCalculation(
        method: (j['method'] ?? '') as String,
        calculationId: (j['calculationId'] as num?)?.toInt() ?? 0,
        layer: (j['layer'] ?? '') as String,
      );
}
