/// Tradução de `FertilizationContext.java`, `Doses.java` e
/// `RegionalFertilization.java` (backend).
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../model/fertilization_models.dart';
import '../../model/interpretation_models.dart';

/// `FertilizationContext`: o que a tabela de adubação da região precisa, com as
/// classes de P e K já da interpretação.
class FertilizationContext {
  const FertilizationContext(
    this.expectedYield,
    this.phosphorus,
    this.potassium,
    this.clayPercent,
    this.totalCec,
    this.organicMatterPercent,
    this.croppingOrder,
    this.previousCrop,
    this.cropHistory,
  );

  factory FertilizationContext.of(FertilizationRequest request) => FertilizationContext(
    request.expectedYield!,
    _attribute(request, InterpretedAttribute.phosphorus),
    _attribute(request, InterpretedAttribute.potassium),
    request.clayPercent,
    request.totalCec,
    request.organicMatterPercent,
    request.croppingOrder,
    request.previousCrop,
    request.cropHistory,
  );

  final JavaDecimal expectedYield;
  final AttributeInterpretation? phosphorus;
  final AttributeInterpretation? potassium;
  final JavaDecimal? clayPercent;
  final JavaDecimal? totalCec;
  final JavaDecimal? organicMatterPercent;
  final CroppingOrder? croppingOrder;
  final PreviousCrop? previousCrop;
  final List<CropHistoryEntry> cropHistory;

  /// Posição da classe de P na escala do manual (1 = a mais baixa); nula sem classe.
  int? get phosphorusClass => _position(phosphorus);

  int? get potassiumClass => _position(potassium);

  String get phosphorusMissing => 'Sem classe de P nesta camada: ${_reasonOf(phosphorus)}';

  String get potassiumMissing => 'Sem classe de K nesta camada: ${_reasonOf(potassium)}';

  static int? _position(AttributeInterpretation? attribute) =>
      attribute != null && attribute.status == InterpretationStatus.available ? attribute.position : null;

  static String _reasonOf(AttributeInterpretation? attribute) =>
      attribute == null || attribute.reason == null ? 'o laudo não traz o teor.' : attribute.reason!;

  static AttributeInterpretation? _attribute(FertilizationRequest request, InterpretedAttribute attribute) {
    for (final a in request.interpretation.attributes) {
      if (a.attribute == attribute) return a;
    }
    return null;
  }
}

/// `Doses`: contas pequenas que as tabelas de adubação repetem.
abstract final class Doses {
  static JavaDecimal kg(int value) => JavaDecimal.fromInt(value);

  /// Quanto a produtividade esperada passa da de referência, em t/ha (zero quando não passa).
  static JavaDecimal tonsAbove(JavaDecimal expectedYield, String reference) {
    final extra = expectedYield.subtract(JavaDecimal.parse(reference));
    return extra.signum > 0 ? extra : JavaDecimal.zero;
  }

  /// Faixa de produtividade pelo teto (o limite comum fica na faixa de baixo);
  /// -1 abaixo do piso ou acima do último teto.
  static int band(JavaDecimal expectedYield, String floor, List<String> ceilings) {
    if (expectedYield.compareTo(JavaDecimal.parse(floor)) < 0) return -1;
    for (var index = 0; index < ceilings.length; index++) {
      if (expectedYield.compareTo(JavaDecimal.parse(ceilings[index])) <= 0) return index;
    }
    return -1;
  }

  static String decimal(JavaDecimal value) => value.stripTrailingZeros().toPlainString().replaceAll('.', ',');
}

/// `RegionalFertilization`: as tabelas de adubação de um manual regional (Strategy).
abstract interface class RegionalFertilization {
  List<NutrientDose> soybean(FertilizationContext context, List<String> assumptions);

  List<NutrientDose> corn(FertilizationContext context, List<String> assumptions);
}
