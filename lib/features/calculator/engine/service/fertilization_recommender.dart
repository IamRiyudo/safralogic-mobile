/// Tradução de `FertilizationRecommender.java` e da montagem de
/// `RecommendFertilizationService.java` (backend).
///
/// Adubação NPK de soja e milho pelo manual da região, a partir das classes de P
/// e K da camada. O que falta para uma dose (classe, produtividade, cultura
/// antecedente) sai como dose sem valor com o motivo, nunca como número chutado.
/// Manuais: Cerrado (Sousa & Lobato, 2004), 5ª Aproximação (CFSEMG, 1999),
/// Boletim 100 (IAC, 1996) e Manual RS/SC (SBCS, 2016); ver cada
/// `fertilization/*_fertilization.dart`.
library;

import '../core/java_decimal.dart';
import '../enums/field_crop.dart';
import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import '../enums/units.dart';
import '../model/fertilization_models.dart';
import '../model/interpretation_models.dart';
import '../model/soil_sample.dart';
import 'fertilization/cerrado_fertilization.dart';
import 'fertilization/fertilization_support.dart';
import 'fertilization/minas_gerais_fertilization.dart';
import 'fertilization/sao_paulo_fertilization.dart';
import 'fertilization/south_fertilization.dart';
import 'interpretation/interpretation_support.dart';
import 'soil_interpretation_service.dart';

const Map<SoilRegion, RegionalFertilization> _regions = {
  SoilRegion.south: SouthFertilization(),
  SoilRegion.cerrado: CerradoFertilization(),
  SoilRegion.minasGerais: MinasGeraisFertilization(),
  SoilRegion.saoPaulo: SaoPauloFertilization(),
};

class FertilizationRecommender {
  const FertilizationRecommender();

  FertilizationRecommendation recommend(FertilizationRequest request) {
    final manual = request.interpretation.manual;
    final regional = _regions[request.region];
    if (regional == null) {
      return _unavailable(request, manual, 'A UF da fazenda não é de uma região com manual na calculadora.');
    }
    if (request.crop != FieldCrop.soybean && request.crop != FieldCrop.corn) {
      return _unavailable(
        request,
        manual,
        'A recomendação de adubação cobre soja e milho: a cultura do talhão '
        '${request.crop == null ? 'não é conhecida.' : 'é ${request.crop!.label}.'}',
      );
    }
    if (request.expectedYield == null || request.expectedYield!.signum <= 0) {
      return _unavailable(request, manual, 'Informe a produtividade esperada: as doses dos manuais dependem dela.');
    }
    final assumptions = <String>[];
    final context = FertilizationContext.of(request);
    final doses = request.crop == FieldCrop.soybean
        ? regional.soybean(context, assumptions)
        : regional.corn(context, assumptions);
    return FertilizationRecommendation(request.region, manual, request.crop, doses, _distinct(assumptions));
  }

  static List<String> _distinct(List<String> items) => items.toSet().toList();

  static FertilizationRecommendation _unavailable(FertilizationRequest request, String? manual, String reason) =>
      FertilizationRecommendation(request.region, manual, request.crop, [
        NutrientDose.none(Nutrient.p2o5, '—', reason),
      ], const []);
}

/// O que o agrônomo informa (`RecommendFertilizationService.Input`); só a produtividade é sempre necessária.
class FertilizationInput {
  const FertilizationInput(this.expectedYield, this.croppingOrder, this.previousCrop, this.cropHistory);

  final JavaDecimal? expectedYield;
  final CroppingOrder? croppingOrder;
  final PreviousCrop? previousCrop;
  final List<CropHistoryEntry> cropHistory;
}

/// A montagem do `RecommendFertilizationService.recommend`: as classes da
/// interpretação, a cultura do talhão, a argila, a CTC e a MO da camada, e o
/// que o agrônomo informa. No servidor a camada vem do banco; offline, de quem chama.
class FertilizationService {
  const FertilizationService([
    this._interpretation = const SoilInterpretationService(),
    this._recommender = const FertilizationRecommender(),
  ]);

  final SoilInterpretationService _interpretation;
  final FertilizationRecommender _recommender;

  FertilizationRecommendation recommend(SoilInterpretationRequest layer, FertilizationInput input) {
    final interpretation = _interpretation.interpret(layer);
    final assumptions = <String>[];
    final crop = FieldCrop.match(layer.crop);
    final extended = layer.extended;
    // Só o N do milho usa a MO; converter para a soja poria uma premissa que não pesa na dose.
    final organicMatterPercent =
        crop != FieldCrop.corn || extended.organicMatter == null || extended.organicMatterUnit == null
        ? null
        : OrganicMatterConversion.convert(
            extended.organicMatter!,
            extended.organicMatterUnit!,
            InterpretationUnit.percent,
            assumptions,
          );
    final recommendation = _recommender.recommend(
      FertilizationRequest(
        region: layer.region,
        crop: crop,
        expectedYield: input.expectedYield,
        interpretation: interpretation,
        clayPercent: extended.clayPercent,
        totalCec: _totalCec(layer),
        organicMatterPercent: organicMatterPercent,
        croppingOrder: input.croppingOrder,
        previousCrop: input.previousCrop,
        cropHistory: input.cropHistory,
      ),
    );
    if (assumptions.isEmpty) return recommendation;
    return FertilizationRecommendation(
      recommendation.region,
      recommendation.manual,
      recommendation.crop,
      recommendation.doses,
      [...recommendation.assumptions, ...assumptions],
    );
  }

  /// CTC a pH 7 (T) da camada, para a corretiva de K do Cerrado; nula quando falta teor.
  static JavaDecimal? _totalCec(SoilInterpretationRequest layer) {
    if (layer.calcium == null || layer.magnesium == null || layer.potassium == null || layer.potentialAcidity == null) {
      return null;
    }
    return SoilSample(
      layer.calcium,
      layer.magnesium,
      layer.potassium,
      layer.sodium,
      layer.aluminum,
      layer.potentialAcidity,
      CationUnit.cmolcDm3,
    ).totalCec();
  }
}
