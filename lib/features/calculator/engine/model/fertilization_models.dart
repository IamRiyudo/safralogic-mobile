/// Tradução dos modelos da adubação (backend, `domain/model`): `NutrientDose`,
/// `FertilizationRecommendation`, `FertilizationRequest` e `CropHistoryEntry`.
/// Só dados; as fontes agronômicas estão nas tabelas de `service/fertilization`.
library;

import '../core/java_decimal.dart';
import '../enums/field_crop.dart';
import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import 'interpretation_models.dart';

/// `NutrientDose`: dose de um nutriente (faixa quando o manual dá mínimo e máximo)
/// ou, sem valor, o motivo.
class NutrientDose {
  const NutrientDose(this.nutrient, this.stage, this.minimum, this.maximum, this.source, this.note, this.reason);

  /// `NutrientDose.of`: um número só.
  factory NutrientDose.of(Nutrient nutrient, String stage, JavaDecimal kilograms, String source, String? note) =>
      NutrientDose(nutrient, stage, kilograms, kilograms, source, note, null);

  /// `NutrientDose.range`.
  factory NutrientDose.range(
    Nutrient nutrient,
    String stage,
    JavaDecimal minimum,
    JavaDecimal maximum,
    String source,
    String? note,
  ) => NutrientDose(nutrient, stage, minimum, maximum, source, note, null);

  /// `NutrientDose.none`.
  factory NutrientDose.none(Nutrient nutrient, String stage, String reason) =>
      NutrientDose(nutrient, stage, null, null, null, null, reason);

  final Nutrient nutrient;
  final String stage;
  final JavaDecimal? minimum;
  final JavaDecimal? maximum;
  final String? source;
  final String? note;
  final String? reason;
}

/// `FertilizationRecommendation`.
class FertilizationRecommendation {
  FertilizationRecommendation(this.region, this.manual, this.crop, List<NutrientDose> doses, List<String> assumptions)
    : doses = List.unmodifiable(doses),
      assumptions = List.unmodifiable(assumptions);

  final SoilRegion region;
  final String? manual;
  final FieldCrop? crop;
  final List<NutrientDose> doses;
  final List<String> assumptions;
}

/// `CropHistoryEntry`.
class CropHistoryEntry {
  const CropHistoryEntry(this.type, this.sacksPerHectare, this.yearsAgo);

  final PreviousCrop type;
  final JavaDecimal sacksPerHectare;
  final int yearsAgo;
}

/// `FertilizationRequest`.
class FertilizationRequest {
  FertilizationRequest({
    required this.region,
    required this.crop,
    required this.expectedYield,
    required this.interpretation,
    this.clayPercent,
    this.totalCec,
    this.organicMatterPercent,
    this.croppingOrder,
    this.previousCrop,
    List<CropHistoryEntry>? cropHistory,
  }) : cropHistory = List.unmodifiable(cropHistory ?? const []);

  final SoilRegion region;
  final FieldCrop? crop;
  final JavaDecimal? expectedYield;
  final SoilInterpretation interpretation;
  final JavaDecimal? clayPercent;
  final JavaDecimal? totalCec;
  final JavaDecimal? organicMatterPercent;
  final CroppingOrder? croppingOrder;
  final PreviousCrop? previousCrop;
  final List<CropHistoryEntry> cropHistory;
}
