/// Tradução dos DTOs de saída do controller (backend, `api/dto/response`):
/// `SoilFertilityIndicesResponse`, `CationBalanceResponse`,
/// `LimingRequirementResponse`, `SmpLimingResponse`,
/// `AluminumCalciumMagnesiumLimingResponse`, `GypsumRequirementResponse`,
/// `CalculationStepResponse`, `MethodReferenceResponse`, `LimeApplicationResponse`,
/// `CorrectionCostResponse`, `LimingCropResponse`, `Boletim100GypsumCropResponse`
/// e `SoilRegionResponse`.
///
/// Monta a árvore com os mesmos nomes de campo. [JavaDecimal] = campo com
/// `@JsonFormat(shape = STRING)` (texto, escala preservada); [RawNumber] = campo
/// `BigDecimal` sem a anotação (número JSON). Ver `wire.dart`.
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/liming_crop.dart';
import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import '../model/inputs.dart';
import '../model/fertilization_models.dart';
import '../model/interpretation_models.dart';
import '../model/results.dart';
import '../model/soil_sample.dart';
import '../model/domain_requests.dart';
import '../service/soil_diagnosis_planner.dart';
import '../service/crop_defaults_resolver.dart';
import 'wire.dart';

typedef Json = Map<String, Object?>;

/// `MethodReferenceResponse.from`.
Json methodReference(AgronomicMethod method) => {
  'code': method.code,
  'name': method.methodName,
  'formula': method.formula,
  'source': method.source,
  'assumptions': method.assumptions,
};

/// `CalculationStepResponse.from`: o `result` é número JSON, não texto.
List<Json> stepsJson(List<CalculationStep> steps) => [
  for (final step in steps)
    {
      'label': step.label,
      'formula': step.formula,
      'substitution': step.substitution,
      'result': step.result == null ? null : RawNumber(step.result!),
      'unit': step.unit,
      'reference': step.reference,
    },
];

/// `CorrectionCostResponse.from`.
Json? costJson(CorrectionCost? cost) => cost == null
    ? null
    : {
        'pricePerTon': cost.pricePerTon,
        'freightPerTon': cost.freightPerTon,
        'deliveredPricePerTon': cost.deliveredPricePerTon,
        'effectiveTonCost': cost.effectiveTonCost,
        'costPerHectare': cost.costPerHectare,
        'totalCost': cost.totalCost,
      };

/// `LimeApplicationResponse.from`: os fatores saem sem zeros à direita.
Json applicationJson(LimeApplication application) => {
  'incorporationDepthCm': application.incorporationDepthCm,
  'coveredSurfacePercent': application.coveredSurfacePercent,
  'depthFactor': application.depthFactor.stripTrailingZeros(),
  'surfaceFactor': application.surfaceFactor.stripTrailingZeros(),
};

/// `LimingCropResponse.from`.
Json limingCropJson(LimingCrop crop) => {
  'code': crop.code,
  'label': crop.label,
  'group': crop.group,
  'maxAluminumSaturation': crop.maxAluminumSaturation,
  'requiredCalciumMagnesium': crop.requiredCalciumMagnesium,
  'targetBaseSaturation': crop.targetBaseSaturation,
  'maxDosePerApplicationTons': crop.maxDosePerApplicationTons,
  'note': crop.note,
};

/// `Boletim100GypsumCropResponse.from`.
Json boletim100CropJson(Boletim100GypsumCrop crop) => {
  'code': crop.code,
  'label': crop.label,
  'maxAluminumSaturation': crop.maxAluminumSaturation,
};

/// `SoilRegionResponse.from`: o padrão primeiro; os demais na ordem do enum.
Json regionJson(SoilRegion region) {
  final defaultMethod = region.limingMethod;
  final accepted = [...region.acceptedLimingMethods]
    ..sort((a, b) {
      final byDefault = (a != defaultMethod ? 1 : 0).compareTo(b != defaultMethod ? 1 : 0);
      return byDefault != 0 ? byDefault : a.index.compareTo(b.index);
    });
  return {
    'region': region.code,
    'limingMethod': defaultMethod?.code,
    'acceptedLimingMethods': [for (final m in accepted) m.code],
    'gypsumMethod': region.gypsumMethod?.code,
  };
}

/// `SoilFertilityIndicesResponse.from`.
Json fertilityIndicesJson(SoilFertilityIndices i) => {
  'sumOfBases': i.sumOfBases,
  'effectiveCec': i.effectiveCec,
  'totalCec': i.totalCec,
  'baseSaturation': i.baseSaturation,
  'aluminumSaturation': i.aluminumSaturation,
  'aluminumSaturationClass': i.aluminumSaturationClass?.code,
  'aluminumSaturationDescription': i.aluminumSaturationClass?.description,
  'sodiumSaturation': i.sodiumSaturation,
  'sodiumSaturationClass': i.sodiumSaturationClass?.code,
  'sodiumSaturationDescription': i.sodiumSaturationClass?.description,
  'steps': stepsJson(i.steps),
  'method': methodReference(i.method),
};

/// `CationBalanceIndicatorResponse.from`.
Json _indicatorJson(CationBalanceIndicator i) => {
  'value': i.value,
  'interpretation': i.interpretation?.code,
  'interpretationDescription': i.interpretation?.description,
  'adequateLowerBound': i.adequateLowerBound,
  'adequateUpperBound': i.adequateUpperBound,
  'reason': i.reason,
  'reference': i.reference,
};

/// `CationBalanceResponse.from`.
Json cationBalanceJson(CationBalance b) => {
  'calciumMagnesiumRatio': _indicatorJson(b.calciumMagnesiumRatio),
  'calciumPotassiumRatio': _indicatorJson(b.calciumPotassiumRatio),
  'magnesiumPotassiumRatio': _indicatorJson(b.magnesiumPotassiumRatio),
  'calciumPlusMagnesiumPotassiumRatio': _indicatorJson(b.calciumPlusMagnesiumPotassiumRatio),
  'calciumSaturation': _indicatorJson(b.calciumSaturation),
  'magnesiumSaturation': _indicatorJson(b.magnesiumSaturation),
  'potassiumSaturation': _indicatorJson(b.potassiumSaturation),
  'potassiumSaturationCerrado': _indicatorJson(b.potassiumSaturationCerrado),
  'steps': stepsJson(b.steps),
  'method': methodReference(b.method),
};

/// `LimingRequirementResponse.from`.
Json limingRequirementJson(LimingRequirement r, SoilRegion region) => {
  'currentBaseSaturation': r.currentBaseSaturation,
  'targetBaseSaturation': r.targetBaseSaturation,
  'totalCec': r.totalCec,
  'correctionFactor': r.correctionFactor,
  'referenceDosePerHectareTons': r.referenceDosePerHectareTons,
  'application': applicationJson(r.application),
  'dosePerHectareTons': r.dosePerHectareTons,
  'totalTons': r.totalTons,
  'regionWarning': region.methodWarning(r.method),
  'cost': costJson(r.cost),
  'steps': stepsJson(r.steps),
  'method': methodReference(r.method),
};

/// `SmpLimingResponse.from`.
Json smpLimingJson(SmpLiming l, SoilRegion region) => {
  'smpIndex': l.smpIndex,
  'targetPh': l.targetPh.label,
  'tabulatedDoseTons': l.tabulatedDoseTons,
  'limestonePrnt': l.limestonePrnt,
  'correctionFactor': l.correctionFactor,
  'referenceDosePerHectareTons': l.referenceDosePerHectareTons,
  'application': applicationJson(l.application),
  'dosePerHectareTons': l.dosePerHectareTons,
  'totalTons': l.totalTons,
  'regionWarning': region.methodWarning(l.method),
  'lowBufferWarning': l.lowBufferWarning,
  'noTillWarning': l.noTillWarning,
  'lowBuffer': l.lowBuffer == null
      ? null
      : {
          'organicMatterPercent': l.lowBuffer!.organicMatterPercent,
          'aluminumCmolc': l.lowBuffer!.aluminumCmolc,
          'requirementTons': l.lowBuffer!.requirementTons,
          'referenceDosePerHectareTons': l.lowBuffer!.referenceDosePerHectareTons,
          'dosePerHectareTons': l.lowBuffer!.dosePerHectareTons,
          'totalTons': l.lowBuffer!.totalTons,
        },
  'cost': costJson(l.cost),
  'steps': stepsJson(l.steps),
  'method': methodReference(l.method),
};

/// `AluminumCalciumMagnesiumLimingResponse.from`.
Json aluminumCalciumMagnesiumLimingJson(AluminumCalciumMagnesiumLiming l, SoilRegion region) => {
  'bufferCapacity': l.bufferCapacity,
  'bufferCapacitySource': l.bufferCapacitySource.code,
  'effectiveCec': l.effectiveCec,
  'maxAluminumSaturation': l.maxAluminumSaturation,
  'requiredCalciumMagnesium': l.requiredCalciumMagnesium,
  'acidityCorrectionTons': l.acidityCorrectionTons,
  'deficiencyCorrectionTons': l.deficiencyCorrectionTons,
  'requirementTons': l.requirementTons,
  'limestonePrnt': l.limestonePrnt,
  'correctionFactor': l.correctionFactor,
  'referenceDosePerHectareTons': l.referenceDosePerHectareTons,
  'application': applicationJson(l.application),
  'dosePerHectareTons': l.dosePerHectareTons,
  'totalTons': l.totalTons,
  'crop': l.crop == null ? null : limingCropJson(l.crop!),
  'cropWarnings': l.cropWarnings,
  'regionWarning': region.methodWarning(l.method),
  'cost': costJson(l.cost),
  'steps': stepsJson(l.steps),
  'method': methodReference(l.method),
};

/// `GypsumRequirementResponse.from`.
Json gypsumRequirementJson(GypsumRequirement g, SoilRegion region) => {
  'dosePerHectareKg': g.dosePerHectareKg,
  'totalKg': g.totalKg,
  'recommendation': g.recommendation.code,
  'recommendationReason': g.recommendationReason,
  'regionWarning': region.methodWarning(g.method),
  'cost': costJson(g.cost),
  'steps': stepsJson(g.steps),
  'method': methodReference(g.method),
};

/// `CropDefaultsResponse.from`.
Json cropDefaultsJson(CropDefaults defaults) => {
  'crop': defaults.crop?.code,
  'cropLabel': defaults.crop?.label,
  'liming': defaults.liming == null
      ? null
      : {
          'targetPh': defaults.liming!.targetPh?.code,
          'targetBaseSaturation': defaults.liming!.targetBaseSaturation,
          'limingCrop': defaults.liming!.limingCrop == null ? null : limingCropJson(defaults.liming!.limingCrop!),
          'source': defaults.liming!.source,
          'note': defaults.liming!.note,
        },
  'limingReason': defaults.limingReason,
  'gypsum': defaults.gypsum == null
      ? null
      : {
          'cropCycleType': defaults.gypsum!.cropCycleType?.code,
          'cycleSource': defaults.gypsum!.cropCycleType == null ? null : GypsumCrop.cycleSource,
          'cycleReason': defaults.gypsum!.cycleReason,
          'boletim100Crop': defaults.gypsum!.boletim100Crop.code,
          'boletim100Source': GypsumCrop.boletim100Source,
        },
};

/// `SoilInterpretationResponse.from`: o `value` de cada atributo é número JSON.
Json soilInterpretationJson(SoilInterpretation interpretation) => {
  'region': interpretation.region.code,
  'manual': interpretation.manual,
  'attributes': [
    for (final item in interpretation.attributes)
      {
        'attribute': item.attribute.code,
        'label': item.attribute.label,
        'status': item.status.code,
        'value': item.value == null ? null : RawNumber(item.value!),
        'unit': item.unit?.code,
        'unitSymbol': item.unit?.symbol,
        'className': item.className,
        'position': item.position,
        'scale': item.scale,
        'source': item.source,
        'assumptions': item.assumptions,
        'reason': item.reason,
      },
  ],
};

/// `FertilizationResponse.from`: `minimum` e `maximum` de cada dose são número JSON.
Json fertilizationJson(FertilizationRecommendation r) => {
  'region': r.region.code,
  'manual': r.manual,
  'crop': r.crop?.code,
  'cropLabel': r.crop?.label,
  'doses': [
    for (final dose in r.doses)
      {
        'nutrient': dose.nutrient.code,
        'nutrientLabel': dose.nutrient.label,
        'stage': dose.stage,
        'minimum': dose.minimum == null ? null : RawNumber(dose.minimum!),
        'maximum': dose.maximum == null ? null : RawNumber(dose.maximum!),
        'source': dose.source,
        'note': dose.note,
        'reason': dose.reason,
      },
  ],
  'assumptions': r.assumptions,
};

/// O pedido de domínio de um cálculo planejado, em JSON (o que a gravação envia).
/// Campo ausente não vai no JSON (como no pedido que o app manda ao servidor).
Json plannedRequestJson(Object request) => _withoutNulls(_plannedRequest(request));

Json _withoutNulls(Json json) => {
  for (final entry in json.entries)
    if (entry.value != null) entry.key: entry.value,
};

Json _plannedRequest(Object request) {
  Json application(LimeApplication a) => {
    'incorporationDepthCm': a.incorporationDepthCm,
    'coveredSurfacePercent': a.coveredSurfacePercent,
  };
  return switch (request) {
    SoilSample s => {
      'calcium': s.calcium,
      'magnesium': s.magnesium,
      'potassium': s.potassium,
      'sodium': s.sodium,
      'aluminum': s.aluminum,
      'potentialAcidity': s.potentialAcidity,
      'unit': s.unit.code,
    },
    LimingRequirementDomainRequest r => {
      'sample': plannedRequestJson(r.sample),
      'targetBaseSaturation': r.targetBaseSaturation,
      'limestonePrnt': r.limestonePrnt,
      'areaHectares': r.areaHectares,
      'application': application(r.application!),
    },
    SmpLimingDomainRequest r => {
      'smpIndex': r.smpIndex,
      'targetPh': r.targetPh.code,
      'limestonePrnt': r.limestonePrnt,
      'areaHectares': r.areaHectares,
      'application': application(r.application!),
    },
    GypsumRequirementDomainRequest r => {
      'clayContent': r.clayContent,
      'clayUnit': r.clayUnit.code,
      'cropCycleType': r.cropCycleType.code,
      'subsurfaceAluminumSaturation': r.subsurfaceAluminumSaturation,
      'subsurfaceCalcium': r.subsurfaceCalcium,
      'calciumUnit': r.calciumUnit?.code,
      'areaHectares': r.areaHectares,
    },
    Boletim100GypsumDomainRequest r => {
      'clayContent': r.clayContent,
      'clayUnit': r.clayUnit.code,
      'crop': r.crop?.code,
      'subsurfaceAluminumSaturation': r.subsurfaceAluminumSaturation,
      'subsurfaceCalcium': r.subsurfaceCalcium,
      'calciumUnit': r.calciumUnit?.code,
      'areaHectares': r.areaHectares,
    },
    _ => throw ArgumentError('Pedido desconhecido: $request'),
  };
}

/// O plano do diagnóstico: `calculations` (o que gravar, com o pedido),
/// `generated` (o que o servidor devolve em `SoilDiagnosisResponse.generated`,
/// sem o id, que vem da gravação) e `pending`.
Json diagnosisPlanJson(DiagnosisPlan plan) => {
  'calculations': [
    for (final c in plan.calculations)
      {
        'method': c.method.code,
        'fieldId': c.fieldId,
        'layerId': c.layerId,
        'automatic': true,
        'request': plannedRequestJson(c.request),
      },
  ],
  'generated': [
    for (final c in plan.calculations) {'method': c.method.code, 'layer': c.layer},
  ],
  'pending': plan.pending,
};
