/// Tradução de `SaoPauloInterpretation.java` (backend).
///
/// São Paulo: RAIJ, B. van; CANTARELLA, H.; QUAGGIO, J. A.; FURLANI, A. M. C.
/// (eds.). Recomendações de adubação e calagem para o Estado de São Paulo,
/// Boletim Técnico 100 (IAC), 2ª ed., 1996. Quadros 4.1 (K e P resina), 4.2 (V%,
/// camada arável), 4.3 (Ca, Mg e S) e 4.4 (micronutrientes), em mmolc/dm³. Para
/// o K o Boletim diz que os extratores dão resultados comparáveis. O m% não tem classe.
library;

import '../../enums/field_crop.dart';
import '../../enums/simple_enums.dart';
import '../../enums/units.dart';
import '../../model/interpretation_models.dart';
import 'interpretation_support.dart';

const String _manual =
    'Recomendações de adubação e calagem para o Estado de São Paulo, Boletim Técnico 100, 2ª ed. (Raij, Cantarella, Quaggio & Furlani, eds.; IAC, 1996)';
const String _book = 'Raij et al. (1996), Boletim 100 (IAC), 2ª ed., ';

final InterpretationTable _potassium = InterpretationTable.of('${_book}Quadro 4.1', InterpretationUnit.mmolcDm3, [
  upTo('Muito baixo', '0.7'),
  upTo('Baixo', '1.5'),
  upTo('Médio', '3.0'),
  upTo('Alto', '6.0'),
  above('Muito alto'),
]);
final InterpretationTable _baseSaturation = InterpretationTable.of('${_book}Quadro 4.2', InterpretationUnit.percent, [
  upTo('Muito baixa', '25'),
  upTo('Baixa', '50'),
  upTo('Média', '70'),
  upTo('Alta', '90'),
  above('Muito alta'),
]);
final InterpretationTable _calcium = InterpretationTable.of('${_book}Quadro 4.3', InterpretationUnit.mmolcDm3, [
  upTo('Baixo', '3'),
  upTo('Médio', '7'),
  above('Alto'),
]);
final InterpretationTable _magnesium = InterpretationTable.of('${_book}Quadro 4.3', InterpretationUnit.mmolcDm3, [
  upTo('Baixo', '4'),
  upTo('Médio', '8'),
  above('Alto'),
]);

const String _sulfurExtractor =
    'Considera S extraído com fosfato de cálcio 0,01 mol/L, o '
    'extrator do Boletim 100: o laudo não informa o extrator.';
const String _micronutrientExtractors =
    'Considera B por água quente e Cu, Fe, Mn e Zn por DTPA, '
    'os extratores do Quadro 4.4: o laudo não informa o extrator.';

final InterpretationTable _sulfur = InterpretationTable.of('${_book}Quadro 4.3', InterpretationUnit.mgDm3, [
  upTo('Baixo', '4'),
  upTo('Médio', '10'),
  above('Alto'),
]);

InterpretationTable _micronutrient(String label, String low, String medium) => InterpretationTable.of(
  '${_book}Quadro 4.4 ($label)',
  InterpretationUnit.mgDm3,
  [upTo('Baixo', low), upTo('Médio', medium), above('Alto')],
);

final Map<InterpretedAttribute, InterpretationTable> _micronutrients = {
  InterpretedAttribute.boron: _micronutrient('B, água quente', '0.20', '0.60'),
  InterpretedAttribute.copper: _micronutrient('Cu, DTPA', '0.2', '0.8'),
  InterpretedAttribute.iron: _micronutrient('Fe, DTPA', '4', '12'),
  InterpretedAttribute.manganese: _micronutrient('Mn, DTPA', '1.2', '5.0'),
  InterpretedAttribute.zinc: _micronutrient('Zn, DTPA', '0.5', '1.2'),
};

InterpretationTable _phosphorus(String group, String veryLow, String low, String medium, String high) =>
    InterpretationTable.of('${_book}Quadro 4.1 (P resina, $group)', InterpretationUnit.mgDm3, [
      upTo('Muito baixo', veryLow),
      upTo('Baixo', low),
      upTo('Médio', medium),
      upTo('Alto', high),
      above('Muito alto'),
    ]);

/// Quadro 4.1, P resina, por grupo de cultura.
final InterpretationTable _forestry = _phosphorus('florestais', '2', '5', '8', '16');
final InterpretationTable _perennial = _phosphorus('perenes', '5', '12', '30', '60');
final InterpretationTable _annual = _phosphorus('anuais', '6', '15', '40', '80');
final InterpretationTable _vegetable = _phosphorus('hortaliças', '10', '25', '60', '120');

/// Só as culturas cujo grupo é claro; cana, mandioca, alfafa e erva-mate ficam de fora.
final Map<FieldCrop, InterpretationTable> _phosphorusByCrop = {
  for (final crop in const [
    FieldCrop.soybean,
    FieldCrop.corn,
    FieldCrop.wheat,
    FieldCrop.bean,
    FieldCrop.sorghum,
    FieldCrop.whiteOat,
    FieldCrop.blackOat,
    FieldCrop.rye,
    FieldCrop.barley,
    FieldCrop.uplandRice,
    FieldCrop.irrigatedRice,
    FieldCrop.cotton,
    FieldCrop.sunflower,
    FieldCrop.peanut,
    FieldCrop.canola,
    FieldCrop.tobacco,
  ])
    crop: _annual,
  for (final crop in const [FieldCrop.coffee, FieldCrop.citrus, FieldCrop.banana, FieldCrop.grape, FieldCrop.apple])
    crop: _perennial,
  FieldCrop.potato: _vegetable,
  FieldCrop.tomato: _vegetable,
  FieldCrop.eucalyptus: _forestry,
};

class SaoPauloInterpretation implements RegionalInterpretation {
  const SaoPauloInterpretation();

  @override
  String get manual => _manual;

  @override
  TableChoice calcium(InterpretationContext context) => surfaceOnly(context, _calcium);

  @override
  TableChoice magnesium(InterpretationContext context) => surfaceOnly(context, _magnesium);

  @override
  TableChoice potassium(InterpretationContext context) => surfaceOnly(context, _potassium);

  @override
  TableChoice baseSaturation(InterpretationContext context) => surfaceOnly(context, _baseSaturation);

  @override
  TableChoice aluminumSaturation(InterpretationContext context) => unavailable(InterpretationTexts.noClassInManual);

  /// Quadro 4.1: P por resina, com os limites do grupo da cultura.
  @override
  TableChoice phosphorus(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    final extractor = phosphorusExtractor(context);
    if (extractor != ReportedExtractor.resin) {
      return unavailable(
        extractor == ReportedExtractor.unknown
            ? InterpretationTexts.noPhosphorusExtractor
            : InterpretationTexts.phosphorusOtherExtractor(extractor, 'resina'),
      );
    }
    if (context.crop == null || context.crop!.trim().isEmpty) {
      return unavailable(
        'A classe de P do Boletim 100 depende do grupo da cultura (florestais, '
        'perenes, anuais ou hortaliças), e ${InterpretationTexts.noCrop}',
      );
    }
    final crop = FieldCrop.match(context.crop);
    final table = crop == null ? null : _phosphorusByCrop[crop];
    if (table == null) {
      return unavailable(
        'A cultura "${context.crop!.trim()}" não cai sem dúvida em um dos '
        'quatro grupos do Quadro 4.1 (florestais, perenes, anuais ou hortaliças): sem classe de P.',
      );
    }
    return useTable(table);
  }

  @override
  TableChoice organicMatter(InterpretationContext context) =>
      unavailable('O Boletim 100 não classifica a MO: usa o teor só como indicação de textura (item 4.6).');

  /// Quadro 4.3, extrator fosfato de cálcio 0,01 mol/L.
  @override
  TableChoice sulfur(InterpretationContext context) => surfaceOnly(context, _sulfur, [_sulfurExtractor]);

  /// Quadro 4.4: B por água quente, Cu, Fe, Mn e Zn por DTPA.
  @override
  TableChoice micronutrient(InterpretedAttribute attribute, InterpretationContext context) =>
      surfaceOnly(context, _micronutrients[attribute]!, [_micronutrientExtractors]);
}
