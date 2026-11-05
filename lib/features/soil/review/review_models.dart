// Modelos da revisão do laudo: a camada lida pela IA, a conferência dos índices,
// as classes do manual e a adubação. O app não converte nem calcula nada: lê o
// que o backend devolve (`SoilAnalysisLayerResponse`, `InterpretationResponse`).

/// Unidade em que o laudo imprime um teor (`LayerReadingUnit` do backend).
enum ReviewUnit {
  cmolc('CMOLC_DM3', 'cmolc/dm³'),
  mmolc('MMOLC_DM3', 'mmolc/dm³'),
  mgDm3('MG_DM3', 'mg/dm³'),
  percent('PERCENT', '%'),
  gKg('G_KG', 'g/kg');

  const ReviewUnit(this.code, this.label);
  final String code;
  final String label;

  static ReviewUnit? parse(Object? v) {
    for (final u in values) {
      if (u.code == v) return u;
    }
    return null;
  }
}

enum ReviewGroup { exchange, others }

const _cationUnits = [ReviewUnit.cmolc, ReviewUnit.mmolc, ReviewUnit.mgDm3];

/// Teor que o agrônomo pode corrigir (`EditableLayerField`), na ordem em que o
/// laudo imprime: complexo de troca e depois o resto.
enum ReviewField {
  calcium('CALCIUM', 'calcium', 'Cálcio', 'Ca', ReviewUnit.cmolc, _cationUnits, ReviewGroup.exchange),
  magnesium('MAGNESIUM', 'magnesium', 'Magnésio', 'Mg', ReviewUnit.cmolc, _cationUnits, ReviewGroup.exchange),
  potassium('POTASSIUM', 'potassium', 'Potássio', 'K', ReviewUnit.cmolc, _cationUnits, ReviewGroup.exchange),
  sodium('SODIUM', 'sodium', 'Sódio', 'Na', ReviewUnit.cmolc, _cationUnits, ReviewGroup.exchange),
  aluminum('ALUMINUM', 'aluminum', 'Alumínio', 'Al', ReviewUnit.cmolc, _cationUnits, ReviewGroup.exchange),
  // Titulação: não há peso equivalente para mg/dm³.
  potentialAcidity('POTENTIAL_ACIDITY', 'potentialAcidity', 'Acidez potencial', 'H+Al', ReviewUnit.cmolc,
      [ReviewUnit.cmolc, ReviewUnit.mmolc], ReviewGroup.exchange),
  phWater('PH_WATER', 'phWater', 'pH em água', 'pH', null, [], ReviewGroup.others),
  smpIndex('SMP_INDEX', 'smpIndex', 'Índice SMP', 'SMP', null, [], ReviewGroup.others),
  clay('CLAY_PERCENT', 'clayPercent', 'Argila', 'Argila', ReviewUnit.percent, [ReviewUnit.percent, ReviewUnit.gKg],
      ReviewGroup.others),
  organicMatter('ORGANIC_MATTER', 'organicMatter', 'Matéria orgânica', 'MO', null, [], ReviewGroup.others),
  phosphorus('PHOSPHORUS', 'phosphorus', 'Fósforo', 'P', null, [], ReviewGroup.others);

  const ReviewField(this.code, this.jsonKey, this.label, this.symbol, this.canonical, this.units, this.group);

  final String code;
  final String jsonKey;
  final String label;
  final String symbol;

  /// Unidade em que o backend grava (nula em pH, SMP, MO e P).
  final ReviewUnit? canonical;

  /// Unidades em que o laudo pode trazer o teor; o backend converte.
  final List<ReviewUnit> units;
  final ReviewGroup group;

  static ReviewField? parse(Object? v) {
    for (final f in values) {
      if (f.code == v) return f;
    }
    return null;
  }
}

/// Um número com a unidade em que aparece (nula: sem conversão).
class ValueInUnit {
  const ValueInUnit(this.value, this.unit);

  final double? value;
  final ReviewUnit? unit;

  @override
  bool operator ==(Object other) => other is ValueInUnit && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);
}

/// Conferência de um índice impresso contra o recalculado (`IndexCheckResponse`).
enum CheckStatus {
  ok('OK'),
  divergent('DIVERGENT'),
  outOfRange('OUT_OF_RANGE'),
  notPossible('NOT_POSSIBLE');

  const CheckStatus(this.code);
  final String code;

  static CheckStatus? parse(Object? v) {
    for (final s in values) {
      if (s.code == v) return s;
    }
    return null;
  }
}

class IndexCheck {
  const IndexCheck({required this.index, required this.status, this.calculated, this.declared, this.divergencePct});

  final String index;
  final CheckStatus status;
  final double? calculated;
  final double? declared;
  final double? divergencePct;
}

class OutOfRange {
  const OutOfRange({
    required this.attribute,
    required this.value,
    required this.minimum,
    required this.maximum,
    required this.suspectedUnits,
  });

  final String attribute;
  final double value;
  final double minimum;
  final double maximum;
  final List<String> suspectedUnits;
}

class EditedField {
  const EditedField({required this.field, this.originalValue, this.originalReadingValue, this.originalReadingUnit});

  final ReviewField field;
  final double? originalValue;
  final double? originalReadingValue;
  final ReviewUnit? originalReadingUnit;
}

double? _num(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

/// Uma linha do laudo (profundidade ou amostra), já normalizada pelo backend.
class SoilLayer {
  const SoilLayer({
    required this.id,
    required this.rowIndex,
    required this.values,
    required this.readings,
    required this.edited,
    required this.extras,
    this.sampleLabel,
    this.depthFromCm,
    this.depthToCm,
    this.fieldId,
    this.depthFromLink = false,
    this.organicMatterUnit,
    this.phosphorusMethod,
    this.potassiumMethod,
    this.pageNumber,
    this.sourceRowLabel,
    this.consistency,
    this.indexChecks,
    this.outOfRange = const [],
  });

  final int id;
  final int rowIndex;
  final String? sampleLabel;
  final int? depthFromCm;
  final int? depthToCm;
  final int? fieldId;
  final bool depthFromLink;

  /// O que está gravado, na unidade canônica de cada campo.
  final Map<ReviewField, double> values;

  /// O número como o laudo imprime, com a unidade do laudo.
  final Map<ReviewField, ValueInUnit> readings;
  final Map<ReviewField, EditedField> edited;

  /// Demais resultados (só leitura): extratores, pH em CaCl2, S, micros e textura.
  final Map<String, Object> extras;
  final String? organicMatterUnit;
  final String? phosphorusMethod;
  final String? potassiumMethod;
  final int? pageNumber;
  final String? sourceRowLabel;
  final CheckStatus? consistency;

  /// Nulo nas camadas lidas antes da conferência por índice.
  final List<IndexCheck>? indexChecks;
  final List<OutOfRange> outOfRange;

  factory SoilLayer.fromJson(Map<String, dynamic> j) {
    final values = <ReviewField, double>{};
    for (final f in ReviewField.values) {
      final v = _num(j[f.jsonKey]);
      if (v != null) values[f] = v;
    }
    final readings = <ReviewField, ValueInUnit>{};
    for (final r in (j['readings'] as List? ?? const []).whereType<Map>()) {
      final field = ReviewField.parse(r['field']);
      final value = _num(r['value']);
      if (field != null && value != null) readings[field] = ValueInUnit(value, ReviewUnit.parse(r['unit']));
    }
    final edited = <ReviewField, EditedField>{};
    for (final e in (j['editedFields'] as List? ?? const []).whereType<Map>()) {
      final field = ReviewField.parse(e['field']);
      if (field == null) continue;
      edited[field] = EditedField(
        field: field,
        originalValue: _num(e['originalValue']),
        originalReadingValue: _num(e['originalReadingValue']),
        originalReadingUnit: ReviewUnit.parse(e['originalReadingUnit']),
      );
    }
    final extras = <String, Object>{};
    for (final key in const [
      'phosphorusMethod',
      'potassiumMethod',
      'phCacl2',
      'sulfur',
      'boron',
      'copper',
      'iron',
      'manganese',
      'zinc',
      'sandPercent',
      'siltPercent',
    ]) {
      final v = j[key];
      if (v is num) extras[key] = v.toDouble();
      if (v is String && v.isNotEmpty) extras[key] = v;
    }
    final checks = j['indexChecks'];
    return SoilLayer(
      id: (j['id'] as num).toInt(),
      rowIndex: (j['rowIndex'] as num?)?.toInt() ?? 0,
      sampleLabel: j['sampleLabel'] as String?,
      depthFromCm: (j['depthFromCm'] as num?)?.toInt(),
      depthToCm: (j['depthToCm'] as num?)?.toInt(),
      fieldId: (j['fieldId'] as num?)?.toInt(),
      depthFromLink: j['depthFromLink'] == true,
      values: values,
      readings: readings,
      edited: edited,
      extras: extras,
      organicMatterUnit: j['organicMatterUnit'] as String?,
      phosphorusMethod: j['phosphorusMethod'] as String?,
      potassiumMethod: j['potassiumMethod'] as String?,
      pageNumber: (j['pageNumber'] as num?)?.toInt(),
      sourceRowLabel: j['sourceRowLabel'] as String?,
      consistency: CheckStatus.parse(j['consistencyStatus']),
      indexChecks: checks is List
          ? [
              for (final c in checks.whereType<Map>())
                IndexCheck(
                  index: (c['index'] ?? '') as String,
                  status: CheckStatus.parse(c['status']) ?? CheckStatus.notPossible,
                  calculated: _num(c['calculated']),
                  declared: _num(c['declared']),
                  divergencePct: _num(c['divergencePct']),
                ),
            ]
          : null,
      outOfRange: [
        for (final o in (j['outOfRangeValues'] as List? ?? const []).whereType<Map>())
          OutOfRange(
            attribute: (o['attribute'] ?? '') as String,
            value: _num(o['value']) ?? 0,
            minimum: _num(o['minimum']) ?? 0,
            maximum: _num(o['maximum']) ?? 0,
            suspectedUnits: (o['suspectedUnits'] as List? ?? const []).whereType<String>().toList(),
          ),
      ],
    );
  }
}

/// Classe de um atributo da camada pelo manual da região (`ClasseDoAtributo`).
class AttributeClass {
  const AttributeClass({
    required this.attribute,
    required this.label,
    required this.available,
    required this.scale,
    required this.assumptions,
    this.value,
    this.unitSymbol,
    this.className,
    this.position,
    this.source,
    this.reason,
  });

  final String attribute;
  final String label;
  final bool available;
  final double? value;
  final String? unitSymbol;
  final String? className;
  final int? position;
  final List<String> scale;
  final String? source;
  final List<String> assumptions;
  final String? reason;

  factory AttributeClass.fromJson(Map<String, dynamic> j) => AttributeClass(
        attribute: (j['attribute'] ?? '') as String,
        label: (j['label'] ?? '') as String,
        available: j['status'] == 'AVAILABLE',
        value: _num(j['value']),
        unitSymbol: j['unitSymbol'] as String?,
        className: j['className'] as String?,
        position: (j['position'] as num?)?.toInt(),
        scale: (j['scale'] as List? ?? const []).whereType<String>().toList(),
        source: j['source'] as String?,
        assumptions: (j['assumptions'] as List? ?? const []).whereType<String>().toList(),
        reason: j['reason'] as String?,
      );
}

class LayerInterpretation {
  const LayerInterpretation({required this.attributes, this.manual});

  final String? manual;
  final List<AttributeClass> attributes;

  factory LayerInterpretation.fromJson(Map<String, dynamic> j) => LayerInterpretation(
        manual: j['manual'] as String?,
        attributes: [
          for (final a in (j['attributes'] as List? ?? const []).whereType<Map>())
            AttributeClass.fromJson(a.cast<String, dynamic>()),
        ],
      );
}

/// Uma dose da adubação: mínimo igual ao máximo quando o manual dá um número.
class FertilizationDose {
  const FertilizationDose({
    required this.nutrientLabel,
    required this.stage,
    this.minimum,
    this.maximum,
    this.source,
    this.note,
    this.reason,
  });

  final String nutrientLabel;
  final String stage;
  final double? minimum;
  final double? maximum;
  final String? source;
  final String? note;
  final String? reason;

  factory FertilizationDose.fromJson(Map<String, dynamic> j) => FertilizationDose(
        nutrientLabel: (j['nutrientLabel'] ?? j['nutrient'] ?? '') as String,
        stage: (j['stage'] ?? '') as String,
        minimum: _num(j['minimum']),
        maximum: _num(j['maximum']),
        source: j['source'] as String?,
        note: j['note'] as String?,
        reason: j['reason'] as String?,
      );
}

class Fertilization {
  const Fertilization({required this.doses, required this.assumptions, this.manual, this.cropLabel});

  final String? manual;
  final String? cropLabel;
  final List<FertilizationDose> doses;
  final List<String> assumptions;

  factory Fertilization.fromJson(Map<String, dynamic> j) => Fertilization(
        manual: j['manual'] as String?,
        cropLabel: j['cropLabel'] as String?,
        doses: [
          for (final d in (j['doses'] as List? ?? const []).whereType<Map>())
            FertilizationDose.fromJson(d.cast<String, dynamic>()),
        ],
        assumptions: (j['assumptions'] as List? ?? const []).whereType<String>().toList(),
      );
}

/// Laudo com a data da revisão (`reviewedAt`), para o cabeçalho da lista.
class ReviewedAnalysis {
  const ReviewedAnalysis({required this.id, required this.fieldId, required this.fileName, this.reviewedAt, this.labName, this.status});

  final int id;
  final int fieldId;
  final String fileName;
  final DateTime? reviewedAt;
  final String? labName;
  final String? status;

  factory ReviewedAnalysis.fromJson(Map<String, dynamic> j) => ReviewedAnalysis(
        id: (j['id'] as num).toInt(),
        fieldId: (j['fieldId'] as num?)?.toInt() ?? 0,
        fileName: (j['fileName'] ?? 'laudo.pdf') as String,
        reviewedAt: DateTime.tryParse('${j['reviewedAt']}')?.toLocal(),
        labName: j['labName'] as String?,
        status: j['extractionStatus'] as String?,
      );
}
