/// Tradução dos registros de resultado do domínio (backend, `domain/model`):
/// `CalculationStep`, `CorrectionCost`, `LimingRequirement`, `LowBufferLiming`,
/// `SmpLiming`, `GypsumRequirement`, `AluminumCalciumMagnesiumLiming`,
/// `CationBalance`, `CationBalanceIndicator` e `SoilFertilityIndices`.
///
/// São só dados: as fontes agronômicas vivem nas calculadoras que os produzem
/// (cada uma cita o manual no seu cabeçalho).
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/cation_balance.dart';
import '../enums/liming_crop.dart';
import '../enums/saturation_classes.dart';
import '../enums/simple_enums.dart';
import 'inputs.dart';

/// `CalculationStep`: uma linha da fita de cálculo.
class CalculationStep {
  const CalculationStep(this.label, this.formula, this.substitution, this.result, this.unit, this.reference);

  final String label;
  final String formula;
  final String substitution;
  final JavaDecimal? result;
  final String? unit;
  final String? reference;
}

/// `CorrectionCost`.
class CorrectionCost {
  const CorrectionCost(
    this.pricePerTon,
    this.freightPerTon,
    this.deliveredPricePerTon,
    this.effectiveTonCost,
    this.costPerHectare,
    this.totalCost,
  );

  final JavaDecimal pricePerTon;
  final JavaDecimal? freightPerTon;
  final JavaDecimal deliveredPricePerTon;
  final JavaDecimal? effectiveTonCost;
  final JavaDecimal costPerHectare;
  final JavaDecimal? totalCost;
}

/// `LimingRequirement`: calagem pela saturação por bases.
class LimingRequirement {
  const LimingRequirement(
    this.currentBaseSaturation,
    this.targetBaseSaturation,
    this.totalCec,
    this.correctionFactor,
    this.referenceDosePerHectareTons,
    this.application,
    this.dosePerHectareTons,
    this.totalTons,
    this.cost,
    this.steps,
    this.method,
  );

  final JavaDecimal currentBaseSaturation;
  final JavaDecimal targetBaseSaturation;
  final JavaDecimal totalCec;
  final JavaDecimal correctionFactor;
  final JavaDecimal referenceDosePerHectareTons;
  final LimeApplication application;
  final JavaDecimal dosePerHectareTons;
  final JavaDecimal? totalTons;
  final CorrectionCost? cost;
  final List<CalculationStep> steps;
  final AgronomicMethod method;
}

/// `LowBufferLiming`: dose de solo pouco tamponado (RS/SC, item 5.2.1).
class LowBufferLiming {
  const LowBufferLiming(
    this.organicMatterPercent,
    this.aluminumCmolc,
    this.requirementTons,
    this.referenceDosePerHectareTons,
    this.dosePerHectareTons,
    this.totalTons,
  );

  final JavaDecimal organicMatterPercent;
  final JavaDecimal aluminumCmolc;
  final JavaDecimal requirementTons;
  final JavaDecimal referenceDosePerHectareTons;
  final JavaDecimal dosePerHectareTons;
  final JavaDecimal? totalTons;
}

/// `SmpLiming`: calagem pelo índice SMP.
class SmpLiming {
  const SmpLiming(
    this.smpIndex,
    this.targetPh,
    this.tabulatedDoseTons,
    this.limestonePrnt,
    this.correctionFactor,
    this.referenceDosePerHectareTons,
    this.application,
    this.dosePerHectareTons,
    this.totalTons,
    this.lowBufferWarning,
    this.noTillWarning,
    this.lowBuffer,
    this.cost,
    this.steps,
    this.method,
  );

  final JavaDecimal smpIndex;
  final TargetPh targetPh;
  final JavaDecimal tabulatedDoseTons;
  final JavaDecimal limestonePrnt;
  final JavaDecimal correctionFactor;
  final JavaDecimal referenceDosePerHectareTons;
  final LimeApplication application;
  final JavaDecimal dosePerHectareTons;
  final JavaDecimal? totalTons;
  final String? lowBufferWarning;
  final String? noTillWarning;
  final LowBufferLiming? lowBuffer;
  final CorrectionCost? cost;
  final List<CalculationStep> steps;
  final AgronomicMethod method;
}

/// `GypsumRequirement`.
class GypsumRequirement {
  const GypsumRequirement(
    this.dosePerHectareKg,
    this.totalKg,
    this.recommendation,
    this.recommendationReason,
    this.cost,
    this.steps,
    this.method,
  );

  final JavaDecimal? dosePerHectareKg;
  final JavaDecimal? totalKg;
  final GypsumRecommendation recommendation;
  final String? recommendationReason;
  final CorrectionCost? cost;
  final List<CalculationStep> steps;
  final AgronomicMethod method;
}

/// `AluminumCalciumMagnesiumLiming`: calagem de Minas Gerais (Al e Ca+Mg).
class AluminumCalciumMagnesiumLiming {
  const AluminumCalciumMagnesiumLiming(
    this.bufferCapacity,
    this.bufferCapacitySource,
    this.effectiveCec,
    this.maxAluminumSaturation,
    this.requiredCalciumMagnesium,
    this.acidityCorrectionTons,
    this.deficiencyCorrectionTons,
    this.requirementTons,
    this.limestonePrnt,
    this.correctionFactor,
    this.referenceDosePerHectareTons,
    this.application,
    this.dosePerHectareTons,
    this.totalTons,
    this.crop,
    this.cropWarnings,
    this.cost,
    this.steps,
    this.method,
  );

  final JavaDecimal bufferCapacity;
  final BufferCapacitySource bufferCapacitySource;
  final JavaDecimal effectiveCec;
  final JavaDecimal? maxAluminumSaturation;
  final JavaDecimal requiredCalciumMagnesium;
  final JavaDecimal acidityCorrectionTons;
  final JavaDecimal deficiencyCorrectionTons;
  final JavaDecimal requirementTons;
  final JavaDecimal limestonePrnt;
  final JavaDecimal correctionFactor;
  final JavaDecimal referenceDosePerHectareTons;
  final LimeApplication application;
  final JavaDecimal dosePerHectareTons;
  final JavaDecimal? totalTons;
  final LimingCrop? crop;
  final List<String> cropWarnings;
  final CorrectionCost? cost;
  final List<CalculationStep> steps;
  final AgronomicMethod method;
}

/// `CationBalanceIndicator`.
class CationBalanceIndicator {
  const CationBalanceIndicator(
    this.value,
    this.interpretation,
    this.adequateLowerBound,
    this.adequateUpperBound,
    this.reason,
    this.reference,
  );

  factory CationBalanceIndicator.of(JavaDecimal roundedValue, CationBalanceRange range) => CationBalanceIndicator(
    roundedValue,
    range.classify(roundedValue),
    range.lowerBound,
    range.upperBound,
    null,
    range.reference,
  );

  factory CationBalanceIndicator.undefined(CationBalanceRange range, String reason) =>
      CationBalanceIndicator(null, null, range.lowerBound, range.upperBound, reason, range.reference);

  final JavaDecimal? value;
  final CationBalanceClass? interpretation;
  final JavaDecimal adequateLowerBound;
  final JavaDecimal adequateUpperBound;
  final String? reason;
  final String reference;
}

/// `CationBalance`.
class CationBalance {
  const CationBalance(
    this.calciumMagnesiumRatio,
    this.calciumPotassiumRatio,
    this.magnesiumPotassiumRatio,
    this.calciumPlusMagnesiumPotassiumRatio,
    this.calciumSaturation,
    this.magnesiumSaturation,
    this.potassiumSaturation,
    this.potassiumSaturationCerrado,
    this.steps,
    this.method,
  );

  final CationBalanceIndicator calciumMagnesiumRatio;
  final CationBalanceIndicator calciumPotassiumRatio;
  final CationBalanceIndicator magnesiumPotassiumRatio;
  final CationBalanceIndicator calciumPlusMagnesiumPotassiumRatio;
  final CationBalanceIndicator calciumSaturation;
  final CationBalanceIndicator magnesiumSaturation;
  final CationBalanceIndicator potassiumSaturation;
  final CationBalanceIndicator potassiumSaturationCerrado;
  final List<CalculationStep> steps;
  final AgronomicMethod method;
}

/// `SoilFertilityIndices`.
class SoilFertilityIndices {
  const SoilFertilityIndices(
    this.sumOfBases,
    this.effectiveCec,
    this.totalCec,
    this.baseSaturation,
    this.aluminumSaturation,
    this.aluminumSaturationClass,
    this.sodiumSaturation,
    this.sodiumSaturationClass,
    this.steps,
    this.method,
  );

  final JavaDecimal sumOfBases;
  final JavaDecimal? effectiveCec;
  final JavaDecimal totalCec;
  final JavaDecimal baseSaturation;
  final JavaDecimal? aluminumSaturation;
  final AluminumSaturationClass? aluminumSaturationClass;
  final JavaDecimal? sodiumSaturation;
  final SodiumSaturationClass? sodiumSaturationClass;
  final List<CalculationStep> steps;
  final AgronomicMethod method;
}
