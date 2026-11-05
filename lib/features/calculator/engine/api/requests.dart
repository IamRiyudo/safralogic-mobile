/// Tradução dos DTOs de entrada do controller (backend, `api/dto/request`):
/// `SoilSampleRequest`, `LimeApplicationRequest`, `ProductPriceRequest`,
/// `LimingRequirementRequest`, `SmpLimingRequest`, `GypsumRequirementRequest`,
/// `Boletim100GypsumRequest` e `AluminumCalciumMagnesiumLimingRequest`.
///
/// Cada função lê o corpo, aplica as restrições do Bean Validation com as
/// mesmas mensagens do Java e, sem violação, monta o pedido de domínio
/// (`toDomain()` do Java). Violações vão em [RequestViolations].
library;

import '../core/java_decimal.dart';
import '../enums/liming_crop.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import '../enums/soil_region.dart';
import '../model/domain_requests.dart';
import '../model/fertilization_models.dart';
import '../model/interpretation_models.dart';
import '../model/inputs.dart';
import '../model/soil_sample.dart';
import '../service/fertilization_recommender.dart';
import '../service/soil_diagnosis_planner.dart';
import 'request_reader.dart';

/// `SoilSampleRequest` (+ `toDomain`).
SoilSample? readSoilSample(ObjectReader r) {
  final calcium = r.decimal(
    'calcium',
    notNull: 'O teor de cálcio é obrigatório',
    min: '0.0',
    minMessage: 'O teor de cálcio não pode ser negativo',
  );
  final magnesium = r.decimal(
    'magnesium',
    notNull: 'O teor de magnésio é obrigatório',
    min: '0.0',
    minMessage: 'O teor de magnésio não pode ser negativo',
  );
  final potassium = r.decimal(
    'potassium',
    notNull: 'O teor de potássio é obrigatório',
    min: '0.0',
    minMessage: 'O teor de potássio não pode ser negativo',
  );
  final sodium = r.decimal('sodium', min: '0.0', minMessage: 'O teor de sódio não pode ser negativo');
  final aluminum = r.decimal('aluminum', min: '0.0', minMessage: 'O teor de alumínio não pode ser negativo');
  final potentialAcidity = r.decimal(
    'potentialAcidity',
    notNull: 'A acidez potencial (H+Al) é obrigatória',
    min: '0.0',
    minMessage: 'A acidez potencial não pode ser negativa',
  );
  final unit = r.enumValue('unit', CationUnit.fromCode, notNull: 'A unidade dos teores é obrigatória');
  if (!r.violations.isEmpty) return null;
  return SoilSample(calcium, magnesium, potassium, sodium, aluminum, potentialAcidity, unit);
}

/// O corpo de `SoilSampleRequest` na raiz (índices e balanço).
SoilSample readRootSoilSample(Object? body, RequestViolations violations) {
  final sample = readSoilSample(ObjectReader(body, violations));
  violations.throwIfAny();
  return sample!;
}

/// `LimeApplicationRequest.toDomain`: ausente vira a aplicação de referência.
LimeApplication? _readApplication(ObjectReader r) {
  final app = r.object('application');
  if (app == null) return LimeApplication.standard();
  final depth = app.decimal(
    'incorporationDepthCm',
    min: '5',
    minMessage: 'A profundidade de incorporação deve estar entre 5 e 40 cm',
    max: '40',
    maxMessage: 'A profundidade de incorporação deve estar entre 5 e 40 cm',
  );
  final surface = app.decimal(
    'coveredSurfacePercent',
    min: '1',
    minMessage: 'A superfície coberta deve estar entre 1 e 100 %',
    max: '100',
    maxMessage: 'A superfície coberta deve estar entre 1 e 100 %',
  );
  if (!r.violations.isEmpty) return null;
  return LimeApplication.of(depth, surface);
}

/// `ProductPriceRequest.toDomain`: sem o objeto, sem custo.
ProductPrice? _readPrice(ObjectReader r) {
  final price = r.object('price');
  if (price == null) return null;
  final pricePerTon = price.decimal(
    'pricePerTon',
    min: '0.0',
    minInclusive: false,
    minMessage: 'O preço do produto deve ser maior que zero',
  );
  final freight = price.decimal('freightPerTon', min: '0.0', minMessage: 'O frete não pode ser negativo');
  if (!r.violations.isEmpty) return null;
  return ProductPrice.of(pricePerTon, freight);
}

const String _areaMessage = 'A área deve ser maior que zero';
const String _clayNegative = 'O teor de argila não pode ser negativo';

/// Resultado da leitura: o pedido de domínio e a UF (para o aviso de região).
class ReadRequest<T> {
  const ReadRequest(this.domain, this.stateUf);

  final T domain;
  final String? stateUf;
}

/// `LimingRequirementRequest`.
ReadRequest<LimingRequirementDomainRequest> readLimingRequirement(Object? body, RequestViolations v) {
  final r = ObjectReader(body, v);
  final sampleReader = r.object('sample', notNull: 'Os dados da análise de solo são obrigatórios');
  final sample = sampleReader == null ? null : readSoilSample(sampleReader);
  final target = r.decimal(
    'targetBaseSaturation',
    notNull: 'A saturação por bases desejada é obrigatória',
    min: '0.0',
    minMessage: 'A saturação por bases desejada deve estar entre 0 e 100',
    max: '100.0',
    maxMessage: 'A saturação por bases desejada deve estar entre 0 e 100',
  );
  final prnt = r.decimal(
    'limestonePrnt',
    notNull: 'O PRNT do calcário é obrigatório',
    min: '0.0',
    minInclusive: false,
    minMessage: 'O PRNT do calcário deve ser maior que zero',
    max: '200.0',
    maxMessage: 'O PRNT do calcário deve ser no máximo 200',
  );
  final area = r.decimal('areaHectares', min: '0.0', minInclusive: false, minMessage: _areaMessage);
  final application = _readApplication(r);
  final stateUf = r.string('stateUf');
  final price = _readPrice(r);
  v.throwIfAny();
  return ReadRequest(LimingRequirementDomainRequest(sample!, target!, prnt!, area, application, price), stateUf);
}

/// `SmpLimingRequest`.
ReadRequest<SmpLimingDomainRequest> readSmpLiming(Object? body, RequestViolations v) {
  final r = ObjectReader(body, v);
  final smp = r.decimal(
    'smpIndex',
    notNull: 'O índice SMP é obrigatório',
    min: '3.0',
    minMessage: 'Índice SMP fora da faixa possível',
    max: '8.0',
    maxMessage: 'Índice SMP fora da faixa possível',
  );
  final targetPh = r.enumValue('targetPh', TargetPh.fromCode, notNull: 'O pH desejado é obrigatório');
  final prnt = r.decimal(
    'limestonePrnt',
    notNull: 'O PRNT é obrigatório',
    min: '0.0',
    minInclusive: false,
    minMessage: 'O PRNT deve ser maior que zero',
  );
  final area = r.decimal('areaHectares', min: '0.0', minInclusive: false, minMessage: _areaMessage);
  final application = _readApplication(r);
  final stateUf = r.string('stateUf');
  final organicMatter = r.decimal(
    'organicMatterPercent',
    min: '0.0',
    minMessage: 'A matéria orgânica não pode ser negativa',
    max: '100.0',
    maxMessage: 'A matéria orgânica vai até 100%',
  );
  final aluminum = r.decimal('aluminum', min: '0.0', minMessage: 'O Al trocável não pode ser negativo');
  final aluminumUnit = r.enumValue('aluminumUnit', CationUnit.fromCode);
  final price = _readPrice(r);
  v.throwIfAny();
  return ReadRequest(
    SmpLimingDomainRequest(smp!, targetPh!, prnt!, area, application, organicMatter, aluminum, aluminumUnit, price),
    stateUf,
  );
}

const String _aluminumSaturationRange = 'A saturação por alumínio deve estar entre 0 e 100';

/// `GypsumRequirementRequest`.
ReadRequest<GypsumRequirementDomainRequest> readGypsumRequirement(Object? body, RequestViolations v) {
  final r = ObjectReader(body, v);
  final clay = r.decimal(
    'clayContent',
    notNull: 'O teor de argila é obrigatório',
    min: '0.0',
    minMessage: _clayNegative,
  );
  final clayUnit = r.enumValue('clayUnit', ClayUnit.fromCode, notNull: 'A unidade do teor de argila é obrigatória');
  final cycle = r.enumValue('cropCycleType', CropCycleType.fromCode, notNull: 'O ciclo da cultura é obrigatório');
  final aluminumSaturation = r.decimal(
    'subsurfaceAluminumSaturation',
    min: '0.0',
    minMessage: _aluminumSaturationRange,
    max: '100.0',
    maxMessage: _aluminumSaturationRange,
  );
  final calcium = r.decimal('subsurfaceCalcium', min: '0.0', minMessage: 'O teor de cálcio não pode ser negativo');
  final calciumUnit = r.enumValue('calciumUnit', CationUnit.fromCode);
  final area = r.decimal('areaHectares', min: '0.0', minInclusive: false, minMessage: _areaMessage);
  final stateUf = r.string('stateUf');
  final price = _readPrice(r);
  v.throwIfAny();
  return ReadRequest(
    GypsumRequirementDomainRequest(clay!, clayUnit!, cycle!, aluminumSaturation, calcium, calciumUnit, area, price),
    stateUf,
  );
}

/// `Boletim100GypsumRequest`.
ReadRequest<Boletim100GypsumDomainRequest> readBoletim100Gypsum(Object? body, RequestViolations v) {
  final r = ObjectReader(body, v);
  final clay = r.decimal(
    'clayContent',
    notNull: 'O teor de argila é obrigatório',
    min: '0.0',
    minMessage: _clayNegative,
  );
  final clayUnit = r.enumValue('clayUnit', ClayUnit.fromCode, notNull: 'A unidade do teor de argila é obrigatória');
  final crop = r.enumValue('crop', Boletim100GypsumCrop.fromCode);
  final aluminumSaturation = r.decimal(
    'subsurfaceAluminumSaturation',
    min: '0.0',
    minMessage: _aluminumSaturationRange,
    max: '100.0',
    maxMessage: _aluminumSaturationRange,
  );
  final calcium = r.decimal('subsurfaceCalcium', min: '0.0', minMessage: 'O teor de cálcio não pode ser negativo');
  final calciumUnit = r.enumValue('calciumUnit', CationUnit.fromCode);
  final area = r.decimal('areaHectares', min: '0.0', minInclusive: false, minMessage: _areaMessage);
  final stateUf = r.string('stateUf');
  final price = _readPrice(r);
  v.throwIfAny();
  return ReadRequest(
    Boletim100GypsumDomainRequest(clay!, clayUnit!, crop, aluminumSaturation, calcium, calciumUnit, area, price),
    stateUf,
  );
}

/// `AluminumCalciumMagnesiumLimingRequest`.
ReadRequest<AluminumCalciumMagnesiumLimingDomainRequest> readAluminumCalciumMagnesiumLiming(
  Object? body,
  RequestViolations v,
) {
  final r = ObjectReader(body, v);
  final sampleReader = r.object('sample', notNull: 'Os dados da análise de solo são obrigatórios');
  final sample = sampleReader == null ? null : readSoilSample(sampleReader);
  final clay = r.decimal('clayContent', min: '0.0', minMessage: _clayNegative);
  final clayUnit = r.enumValue('clayUnit', ClayUnit.fromCode);
  final remainingPhosphorus = r.decimal(
    'remainingPhosphorus',
    min: '0.0',
    minMessage: 'O P-remanescente deve estar entre 0 e 60 mg/L',
    max: '60.0',
    maxMessage: 'O P-remanescente deve estar entre 0 e 60 mg/L',
  );
  final maxAluminumSaturation = r.decimal(
    'maxAluminumSaturation',
    min: '0.0',
    minMessage: 'A saturação por alumínio tolerada deve estar entre 0 e 100 %',
    max: '100.0',
    maxMessage: 'A saturação por alumínio tolerada deve estar entre 0 e 100 %',
  );
  final requiredCalciumMagnesium = r.decimal(
    'requiredCalciumMagnesium',
    min: '0.0',
    minInclusive: false,
    minMessage: 'O Ca+Mg exigido deve ser maior que zero',
    max: '5.0',
    maxMessage: 'O Ca+Mg exigido deve ser no máximo 5 cmolc/dm³',
  );
  final prnt = r.decimal(
    'limestonePrnt',
    notNull: 'O PRNT do calcário é obrigatório',
    min: '0.0',
    minInclusive: false,
    minMessage: 'O PRNT do calcário deve ser maior que zero',
  );
  final area = r.decimal('areaHectares', min: '0.0', minInclusive: false, minMessage: _areaMessage);
  final application = _readApplication(r);
  final crop = r.enumValue('crop', LimingCrop.fromCode);
  final stateUf = r.string('stateUf');
  final price = _readPrice(r);
  v.throwIfAny();
  final clayPercent = (clayUnit ?? ClayUnit.percent).toPercent(clay);
  return ReadRequest(
    AluminumCalciumMagnesiumLimingDomainRequest(
      sample!,
      clayPercent,
      remainingPhosphorus,
      maxAluminumSaturation,
      requiredCalciumMagnesium,
      prnt!,
      area,
      application,
      crop,
      price,
    ),
    stateUf,
  );
}

/// Atalho para os testes e a fachada: lê o corpo de um método de calagem ou gesso.
typedef Reader<T> = ReadRequest<T> Function(Object? body, RequestViolations violations);

JavaDecimal? decimalOrNull(Object? value) => value == null ? null : JavaDecimal.fromJson(value);

/// Entrada da interpretação de uma camada (no servidor, `InterpretSoilLayerService`
/// monta o `SoilInterpretationRequest` a partir do laudo gravado; offline, quem
/// chama passa os mesmos dados da camada). Formato: `uf`, `depthFromCm`, `crop`,
/// os teores em cmolc/dm³ (`calcium`, `magnesium`, `potassium`, `sodium`,
/// `aluminum`, `potentialAcidity`), `printed` (teor impresso por atributo, com
/// `value` e `unit`) e `extended` (argila, extratores, P, MO, S e micros).
SoilInterpretationRequest readInterpretationInput(Object? body) {
  final r = ObjectReader(body, RequestViolations());
  JavaDecimal? dec(ObjectReader reader, String key) => decimalOrNull(reader.raw(key));
  ReportedExtractor? extractor(ObjectReader reader, String key) {
    final value = reader.raw(key);
    return value == null ? null : ReportedExtractor.fromCode(value as String);
  }

  final printed = <InterpretedAttribute, PrintedContent>{};
  final printedJson = r.raw('printed');
  if (printedJson is Map) {
    for (final entry in printedJson.entries) {
      final item = ObjectReader(entry.value, r.violations);
      printed[InterpretedAttribute.fromCode(entry.key as String)] = PrintedContent(
        dec(item, 'value'),
        InterpretationUnit.fromCode(item.raw('unit') as String),
      );
    }
  }
  final e = ObjectReader(r.raw('extended'), r.violations);
  final omUnit = e.raw('organicMatterUnit');
  final extended = e.isPresent
      ? SoilExtendedContents(
          clayPercent: dec(e, 'clayPercent'),
          phosphorus: dec(e, 'phosphorus'),
          phosphorusMethod: extractor(e, 'phosphorusMethod'),
          potassiumMethod: extractor(e, 'potassiumMethod'),
          organicMatter: dec(e, 'organicMatter'),
          organicMatterUnit: omUnit == null ? null : InterpretationUnit.fromCode(omUnit as String),
          sulfur: dec(e, 'sulfur'),
          subsoilSulfur: dec(e, 'subsoilSulfur'),
          boron: dec(e, 'boron'),
          copper: dec(e, 'copper'),
          iron: dec(e, 'iron'),
          manganese: dec(e, 'manganese'),
          zinc: dec(e, 'zinc'),
        )
      : SoilExtendedContents.none;
  return SoilInterpretationRequest(
    region: SoilRegion.ofUf(r.string('uf')),
    depthFromCm: (r.raw('depthFromCm') as num?)?.toInt(),
    crop: r.string('crop'),
    calcium: dec(r, 'calcium'),
    magnesium: dec(r, 'magnesium'),
    potassium: dec(r, 'potassium'),
    sodium: dec(r, 'sodium'),
    aluminum: dec(r, 'aluminum'),
    potentialAcidity: dec(r, 'potentialAcidity'),
    printed: printed,
    extended: extended,
  );
}

/// O que o agrônomo informa para a adubação (`FertilizationRequestBody` do
/// controller), no objeto `fertilization` do pedido. A validação do servidor
/// (produtividade de 0,1 a 30 t/ha, até 3 cultivos no histórico) fica com quem
/// monta a tela: aqui chega o valor já aceito.
FertilizationInput readFertilizationInput(Object? body) {
  final r = ObjectReader((body as Map?)?['fertilization'], RequestViolations());
  final order = r.raw('croppingOrder');
  final previous = r.raw('previousCrop');
  final history = r.raw('cropHistory');
  return FertilizationInput(
    decimalOrNull(r.raw('expectedYield')),
    order == null ? null : CroppingOrder.fromCode(order as String),
    previous == null ? null : PreviousCrop.fromCode(previous as String),
    [
      if (history is List)
        for (final item in history.whereType<Map>())
          CropHistoryEntry(
            PreviousCrop.fromCode(item['type'] as String),
            JavaDecimal.fromJson(item['sacksPerHectare']!),
            (item['yearsAgo'] as num).toInt(),
          ),
    ],
  );
}

/// Entrada do diagnóstico do laudo: `report.fieldId`, `layers` (camadas ou
/// amostras lidas) e `fields` (talhão por id, com `area`, `crop` e `uf`). No
/// servidor o `GenerateSoilDiagnosisService` lê isto do banco.
DiagnosisInput readDiagnosisInput(Object? body) {
  final root = ObjectReader(body, RequestViolations());
  JavaDecimal? dec(ObjectReader r, String key) => decimalOrNull(r.raw(key));
  final layers = <DiagnosisLayer>[
    for (final item in (root.raw('layers') as List? ?? const []))
      () {
        final r = ObjectReader(item, root.violations);
        final status = r.raw('consistencyStatus');
        return DiagnosisLayer(
          id: (r.raw('id') as num).toInt(),
          rowIndex: (r.raw('rowIndex') as num?)?.toInt(),
          depthFromCm: (r.raw('depthFromCm') as num?)?.toInt(),
          depthToCm: (r.raw('depthToCm') as num?)?.toInt(),
          sampleLabel: r.string('sampleLabel'),
          calcium: dec(r, 'calcium'),
          magnesium: dec(r, 'magnesium'),
          potassium: dec(r, 'potassium'),
          sodium: dec(r, 'sodium'),
          aluminum: dec(r, 'aluminum'),
          potentialAcidity: dec(r, 'potentialAcidity'),
          clayPercent: dec(r, 'clayPercent'),
          smpIndex: dec(r, 'smpIndex'),
          consistencyStatus: status == null ? null : LayerConsistency.fromCode(status as String),
          fieldId: (r.raw('fieldId') as num?)?.toInt(),
        );
      }(),
  ];
  final fields = <int, DiagnosisField>{
    for (final entry in ((root.raw('fields') as Map?) ?? const {}).entries)
      int.parse(entry.key as String): () {
        final r = ObjectReader(entry.value, root.violations);
        return DiagnosisField(area: dec(r, 'area'), crop: r.string('crop'), uf: r.string('uf'));
      }(),
  };
  return DiagnosisInput(
    reportFieldId: (ObjectReader(root.raw('report'), root.violations).raw('fieldId') as num).toInt(),
    layers: layers,
    fields: fields,
  );
}
