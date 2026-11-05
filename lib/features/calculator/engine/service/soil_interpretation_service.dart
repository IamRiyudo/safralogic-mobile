/// Tradução de `SoilInterpretationService.java` (backend).
///
/// Classes de interpretação de uma camada pelo manual da região: Ca, Mg, K, V%,
/// m% (e P, MO, S e micronutrientes). Sem tabela para a região ou para a
/// camada, o atributo sai NOT_AVAILABLE com o motivo, nunca uma classe de outro
/// manual. O que se assume (extrator do K, profundidade não informada, K
/// convertido de cmolc) sai escrito ao lado da classe.
///
/// Manuais: Sousa & Lobato (2004, Cerrado), 5ª Aproximação (CFSEMG, 1999),
/// Boletim 100 (IAC, 1996) e Manual RS/SC (SBCS, 2016); ver cada
/// `*_interpretation.dart`.
library;

import '../core/java_decimal.dart';
import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import '../enums/units.dart';
import '../model/interpretation_models.dart';
import '../model/results.dart';
import '../model/soil_sample.dart';
import 'interpretation/cerrado_interpretation.dart';
import 'interpretation/interpretation_support.dart';
import 'interpretation/minas_gerais_interpretation.dart';
import 'interpretation/sao_paulo_interpretation.dart';
import 'interpretation/south_interpretation.dart';
import 'soil_fertility_indices_calculator.dart';

/// O subsolo começa em 20 cm: é onde as tabelas de 0 a 20 cm deixam de valer.
const int _subsoilFromCm = 20;

/// 1 cmolc de K = 391 mg (39,1 g/mol, carga 1).
final JavaDecimal _potassiumMgPerCmolc = JavaDecimal.parse('391.0');

const String _unknownDepth = 'Profundidade não informada: usada a tabela da camada de 0 a 20 cm.';
const String _noRegion =
    'A UF da fazenda não é de uma região com manual na calculadora '
    '(RS e SC, SP, MG ou Cerrado): não há tabela para classificar.';
const String _noIndexContents = 'Falta Ca, Mg, K ou H+Al no laudo para calcular este índice.';

final Map<SoilRegion, RegionalInterpretation> _regions = {
  SoilRegion.cerrado: const CerradoInterpretation(),
  SoilRegion.minasGerais: const MinasGeraisInterpretation(),
  SoilRegion.saoPaulo: const SaoPauloInterpretation(),
  SoilRegion.south: const SouthInterpretation(),
};

class SoilInterpretationService {
  const SoilInterpretationService([this._indicesCalculator = const SoilFertilityIndicesCalculator()]);

  final SoilFertilityIndicesCalculator _indicesCalculator;

  SoilInterpretation interpret(SoilInterpretationRequest request) {
    final indices = _indices(request);
    final regional = _regions[request.region];
    final context = InterpretationContext(
      request.depthFromCm != null && request.depthFromCm! >= _subsoilFromCm,
      indices?.totalCec,
      request.crop,
      request.extended,
    );
    final attributes = [
      for (final attribute in InterpretedAttribute.values) _interpret(attribute, request, indices, regional, context),
    ];
    return SoilInterpretation(request.region, regional?.manual, attributes);
  }

  AttributeInterpretation _interpret(
    InterpretedAttribute attribute,
    SoilInterpretationRequest request,
    SoilFertilityIndices? indices,
    RegionalInterpretation? regional,
    InterpretationContext context,
  ) {
    final stored = _stored(attribute, request, indices);
    final storedUnit = _storedUnit(attribute, request.extended);
    if (regional == null) {
      return AttributeInterpretation.notAvailable(attribute, stored, storedUnit, _noRegion);
    }
    if (stored == null) {
      return AttributeInterpretation.notAvailable(attribute, null, storedUnit, _missing(attribute, indices));
    }
    if (attribute == InterpretedAttribute.organicMatter && storedUnit == null) {
      return AttributeInterpretation.notAvailable(
        attribute,
        stored,
        null,
        'A unidade da MO não foi registrada '
        '(laudo lido antes de a leitura guardar a unidade): releia o laudo para classificar.',
      );
    }
    final choice = switch (attribute) {
      InterpretedAttribute.calcium => regional.calcium(context),
      InterpretedAttribute.magnesium => regional.magnesium(context),
      InterpretedAttribute.potassium => regional.potassium(context),
      InterpretedAttribute.baseSaturation => regional.baseSaturation(context),
      InterpretedAttribute.aluminumSaturation => regional.aluminumSaturation(context),
      InterpretedAttribute.phosphorus => regional.phosphorus(context),
      InterpretedAttribute.organicMatter => regional.organicMatter(context),
      InterpretedAttribute.sulfur => regional.sulfur(context),
      InterpretedAttribute.boron ||
      InterpretedAttribute.copper ||
      InterpretedAttribute.iron ||
      InterpretedAttribute.manganese ||
      InterpretedAttribute.zinc => regional.micronutrient(attribute, context),
    };
    switch (choice) {
      case Unavailable(:final reason):
        // Sem classe, o teor ainda aparece como o laudo imprime (47 mg, não 0,1202 cmolc).
        final print = request.printed[attribute];
        return print != null && print.value != null && !_isIndex(attribute)
            ? AttributeInterpretation.notAvailable(attribute, print.value, print.unit, reason)
            : AttributeInterpretation.notAvailable(attribute, stored, storedUnit, reason);
      case UseTable use:
        final assumptions = [...use.assumptions];
        JavaDecimal value;
        if (use.valueOverride != null) {
          value = use.valueOverride!;
        } else if (attribute == InterpretedAttribute.organicMatter) {
          value = OrganicMatterConversion.convert(stored, storedUnit!, use.table.unit, assumptions);
        } else if (_isCation(attribute)) {
          value = _inTableUnit(attribute, stored, use.table.unit, request.printed, assumptions);
        } else {
          value = stored;
        }
        if (request.depthFromCm == null) assumptions.add(_unknownDepth);
        return AttributeInterpretation.available(attribute, value, use.table, assumptions);
    }
  }

  /// O teor como a camada guarda (cmolc/dm3) ou o índice já arredondado, como a tela mostra.
  static JavaDecimal? _stored(
    InterpretedAttribute attribute,
    SoilInterpretationRequest request,
    SoilFertilityIndices? indices,
  ) => switch (attribute) {
    InterpretedAttribute.calcium => request.calcium,
    InterpretedAttribute.magnesium => request.magnesium,
    InterpretedAttribute.potassium => request.potassium,
    InterpretedAttribute.baseSaturation => indices?.baseSaturation,
    InterpretedAttribute.aluminumSaturation => indices?.aluminumSaturation,
    InterpretedAttribute.phosphorus => request.extended.phosphorus,
    InterpretedAttribute.organicMatter => request.extended.organicMatter,
    InterpretedAttribute.sulfur => request.extended.sulfur,
    InterpretedAttribute.boron => request.extended.boron,
    InterpretedAttribute.copper => request.extended.copper,
    InterpretedAttribute.iron => request.extended.iron,
    InterpretedAttribute.manganese => request.extended.manganese,
    InterpretedAttribute.zinc => request.extended.zinc,
  };

  /// A unidade em que o valor guardado está: cmolc nos cátions, % nos índices, mg/dm³ em P, S e micros.
  static InterpretationUnit? _storedUnit(InterpretedAttribute attribute, SoilExtendedContents extended) {
    if (_isIndex(attribute)) return InterpretationUnit.percent;
    if (_isCation(attribute)) return InterpretationUnit.cmolcDm3;
    return attribute == InterpretedAttribute.organicMatter ? extended.organicMatterUnit : InterpretationUnit.mgDm3;
  }

  static bool _isCation(InterpretedAttribute attribute) =>
      attribute == InterpretedAttribute.calcium ||
      attribute == InterpretedAttribute.magnesium ||
      attribute == InterpretedAttribute.potassium;

  static bool _isIndex(InterpretedAttribute attribute) =>
      attribute == InterpretedAttribute.baseSaturation || attribute == InterpretedAttribute.aluminumSaturation;

  static String _missing(InterpretedAttribute attribute, SoilFertilityIndices? indices) => switch (attribute) {
    InterpretedAttribute.calcium => 'O laudo não traz o cálcio.',
    InterpretedAttribute.magnesium => 'O laudo não traz o magnésio.',
    InterpretedAttribute.potassium => 'O laudo não traz o potássio.',
    InterpretedAttribute.baseSaturation => _noIndexContents,
    InterpretedAttribute.aluminumSaturation =>
      indices == null ? _noIndexContents : 'O laudo não traz o Al trocável para calcular o m%.',
    InterpretedAttribute.phosphorus => 'O laudo não traz o fósforo.',
    InterpretedAttribute.organicMatter => 'O laudo não traz a matéria orgânica.',
    InterpretedAttribute.sulfur => 'O laudo não traz o enxofre em mg/dm³.',
    InterpretedAttribute.boron ||
    InterpretedAttribute.copper ||
    InterpretedAttribute.iron ||
    InterpretedAttribute.manganese ||
    InterpretedAttribute.zinc => 'O laudo não traz este micronutriente em mg/dm³.',
  };

  /// O teor na unidade da tabela: o número impresso quando o laudo já o traz nela; senão a
  /// conversão do guardado, exata entre cmolc e mmolc e anotada quando vira mg de K.
  static JavaDecimal _inTableUnit(
    InterpretedAttribute attribute,
    JavaDecimal cmolc,
    InterpretationUnit unit,
    Map<InterpretedAttribute, PrintedContent> printed,
    List<String> assumptions,
  ) {
    final print = printed[attribute];
    if (print != null && print.unit == unit && print.value != null) return print.value!;
    switch (unit) {
      case InterpretationUnit.cmolcDm3:
        return cmolc;
      case InterpretationUnit.mmolcDm3:
        return CationUnit.mmolcDm3.fromCmolcPerDm3(cmolc)!;
      case InterpretationUnit.mgDm3:
        assumptions.add(
          'K convertido de ${InterpretationTexts.decimal(cmolc)} cmolc/dm³ para mg/dm³ (1 cmolc = 391 mg de '
          'K): o laudo não imprimiu o K em mg/dm³.',
        );
        return cmolc.multiply(_potassiumMgPerCmolc);
      default:
        throw StateError('Teor de $attribute não se compara em $unit');
    }
  }

  /// V%, m% e T como os índices mostram; nulos quando falta teor ou a CTC dá zero.
  SoilFertilityIndices? _indices(SoilInterpretationRequest request) {
    if (request.calcium == null ||
        request.magnesium == null ||
        request.potassium == null ||
        request.potentialAcidity == null) {
      return null;
    }
    final sample = SoilSample(
      request.calcium,
      request.magnesium,
      request.potassium,
      request.sodium,
      request.aluminum,
      request.potentialAcidity,
      CationUnit.cmolcDm3,
    );
    return sample.totalCec().signum == 0 ? null : _indicesCalculator.calculate(sample);
  }
}
