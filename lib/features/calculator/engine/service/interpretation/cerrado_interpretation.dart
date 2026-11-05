/// Tradução de `CerradoInterpretation.java` (backend).
///
/// Cerrado: SOUSA, D. M. G. de; LOBATO, E. (eds.). Cerrado: correção do solo e
/// adubação. 2. ed. Brasília: Embrapa Informação Tecnológica, 2004 (7ª impressão,
/// 2017), Anexo 6 - Interpretação dos resultados da análise química do solo para
/// culturas anuais. As tabelas 3, 9 e 12 são da camada de 0 a 20 cm; a 4 é do Ca
/// abaixo de 20 cm; a 5, do m% em qualquer camada.
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../enums/units.dart';
import '../../model/interpretation_models.dart';
import 'interpretation_support.dart';

const String _manual =
    'Cerrado: correção do solo e adubação, 2ª ed. (Sousa & Lobato, eds.; Embrapa Informação Tecnológica, 2004)';
const String _book = 'Sousa & Lobato (2004), Cerrado: correção do solo e adubação, Anexo 6, ';

final JavaDecimal _potassiumCecLimit = JavaDecimal.parse('4.0');

final InterpretationTable _calcium = InterpretationTable.of('${_book}Tabela 3', InterpretationUnit.cmolcDm3, [
  below('Baixo', '1.5'),
  upTo('Adequado', '7.0'),
  above('Alto'),
]);
final InterpretationTable _calciumSubsoil = InterpretationTable.of('${_book}Tabela 4', InterpretationUnit.cmolcDm3, [
  below('Muito baixo', '0.1'),
  upTo('Baixo', '0.5'),
  above('Adequado'),
]);
final InterpretationTable _magnesium = InterpretationTable.of('${_book}Tabela 3', InterpretationUnit.cmolcDm3, [
  below('Baixo', '0.5'),
  upTo('Adequado', '2.0'),
  above('Alto'),
]);
final InterpretationTable _aluminumSaturation = InterpretationTable.of('${_book}Tabela 5', InterpretationUnit.percent, [
  below('Baixa', '20'),
  upTo('Alta', '60'),
  above('Muito alta'),
]);
final InterpretationTable _baseSaturation = InterpretationTable.of('${_book}Tabela 9', InterpretationUnit.percent, [
  upTo('Baixo', '20'),
  upTo('Médio', '35'),
  upTo('Adequado', '60'),
  upTo('Alto', '70'),
  above('Muito alto'),
]);
final InterpretationTable _potassiumLowCec = InterpretationTable.of(
  '${_book}Tabela 12 (CTC a pH 7 menor que 4 cmolc/dm³)',
  InterpretationUnit.mgDm3,
  [upTo('Baixo', '15'), upTo('Médio', '30'), upTo('Adequado', '40'), above('Alto')],
);
final InterpretationTable _potassiumHighCec = InterpretationTable.of(
  '${_book}Tabela 12 (CTC a pH 7 igual ou maior que 4 cmolc/dm³)',
  InterpretationUnit.mgDm3,
  [upTo('Baixo', '25'), upTo('Médio', '50'), upTo('Adequado', '80'), above('Alto')],
);

const String _rainfed =
    'Considera sistema de sequeiro: o manual tem outra tabela para o irrigado, e o talhão não diz se é irrigado.';
const String _micronutrientExtractors =
    'Considera B por água quente e Cu, Mn e Zn por Mehlich-1, os extratores da Tabela 10: o laudo não informa o extrator.';

final JavaDecimal _claySandy = JavaDecimal.parse('15');
final JavaDecimal _clayMedium = JavaDecimal.parse('35');
final JavaDecimal _clayClayey = JavaDecimal.parse('60');
const List<String> _texture = ['argila até 15 %', 'argila de 16 a 35 %', 'argila de 36 a 60 %', 'argila acima de 60 %'];

InterpretationTable _phosphorusRow(int row, String veryLow, String low, String medium, String adequate) =>
    InterpretationTable.of('${_book}Tabela 6 (Mehlich-1, sequeiro, ${_texture[row]})', InterpretationUnit.mgDm3, [
      upTo('Muito baixo', veryLow),
      upTo('Baixo', low),
      upTo('Médio', medium),
      upTo('Adequado', adequate),
      above('Alto'),
    ]);

InterpretationTable _organicMatterRow(int row, String lowBelow, String medium, String adequate) =>
    InterpretationTable.of('${_book}Tabela 1 (${_texture[row]})', InterpretationUnit.percent, [
      below('Baixa', lowBelow),
      upTo('Média', medium),
      upTo('Adequada', adequate),
      above('Alta'),
    ]);

/// Tabela 10: "< baixo", "médio até", "> alto".
InterpretationTable _micronutrient(String label, String lowBelow, String medium) => InterpretationTable.of(
  '${_book}Tabela 10 ($label)',
  InterpretationUnit.mgDm3,
  [below('Baixo', lowBelow), upTo('Médio', medium), above('Alto')],
);

/// Tabela 6 (sequeiro, Mehlich-1), uma por linha de argila.
final List<InterpretationTable> _phosphorusMehlichRainfed = [
  _phosphorusRow(0, '6.0', '12.0', '18.0', '25.0'),
  _phosphorusRow(1, '5.0', '10.0', '15.0', '20.0'),
  _phosphorusRow(2, '3.0', '5.0', '8.0', '12.0'),
  _phosphorusRow(3, '2.0', '3.0', '4.0', '6.0'),
];
final InterpretationTable _phosphorusResinRainfed = InterpretationTable.of(
  '${_book}Tabela 8 (resina, sequeiro)',
  InterpretationUnit.mgDm3,
  [upTo('Muito baixo', '5'), upTo('Baixo', '8'), upTo('Médio', '14'), upTo('Adequado', '20'), above('Alto')],
);

/// Tabela 1, em %: abaixo de, de ... a ..., de ... a ..., acima de.
final List<InterpretationTable> _organicMatter = [
  _organicMatterRow(0, '0.8', '1.0', '1.5'),
  _organicMatterRow(1, '1.6', '2.0', '3.0'),
  _organicMatterRow(2, '2.4', '3.0', '4.5'),
  _organicMatterRow(3, '2.8', '3.5', '5.2'),
];
final InterpretationTable _sulfur = InterpretationTable.of(
  '${_book}Tabela 11 (média de 0-20 e 20-40 cm)',
  InterpretationUnit.mgDm3,
  [upTo('Baixo', '4'), upTo('Médio', '9'), above('Alto')],
);
final Map<InterpretedAttribute, InterpretationTable> _micronutrients = {
  InterpretedAttribute.boron: _micronutrient('B, água quente', '0.2', '0.5'),
  InterpretedAttribute.copper: _micronutrient('Cu, Mehlich-1', '0.4', '0.8'),
  InterpretedAttribute.manganese: _micronutrient('Mn, Mehlich-1', '1.9', '5.0'),
  InterpretedAttribute.zinc: _micronutrient('Zn, Mehlich-1', '1.0', '1.6'),
};

/// Linha da tabela pela argila: até 15, 16 a 35, 36 a 60 e acima de 60 %.
int _textureRow(JavaDecimal clay) {
  if (clay.compareTo(_claySandy) <= 0) return 0;
  if (clay.compareTo(_clayMedium) <= 0) return 1;
  return clay.compareTo(_clayClayey) <= 0 ? 2 : 3;
}

class CerradoInterpretation implements RegionalInterpretation {
  const CerradoInterpretation();

  @override
  String get manual => _manual;

  @override
  TableChoice calcium(InterpretationContext context) => useTable(context.subsoil ? _calciumSubsoil : _calcium);

  @override
  TableChoice magnesium(InterpretationContext context) => surfaceOnly(context, _magnesium);

  @override
  TableChoice potassium(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    if (context.totalCec == null) return unavailable(InterpretationTexts.noTotalCec);
    return mehlich1Potassium(
      context,
      context.totalCec!.compareTo(_potassiumCecLimit) < 0 ? _potassiumLowCec : _potassiumHighCec,
    );
  }

  @override
  TableChoice baseSaturation(InterpretationContext context) => surfaceOnly(context, _baseSaturation);

  @override
  TableChoice aluminumSaturation(InterpretationContext context) => useTable(_aluminumSaturation);

  /// Tabela 6 (Mehlich-1, pela argila) ou 8 (resina), as de sequeiro.
  @override
  TableChoice phosphorus(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    final extractor = phosphorusExtractor(context);
    if (extractor == ReportedExtractor.resin) return useTable(_phosphorusResinRainfed, [_rainfed]);
    if (extractor != ReportedExtractor.mehlich1) {
      return unavailable(
        extractor == ReportedExtractor.unknown
            ? InterpretationTexts.noPhosphorusExtractor
            : InterpretationTexts.phosphorusOtherExtractor(extractor, 'Mehlich-1 ou resina'),
      );
    }
    final clay = context.extended.clayPercent;
    if (clay == null) return unavailable(InterpretationTexts.noClayForPhosphorus);
    return useTable(_phosphorusMehlichRainfed[_textureRow(clay)], [_rainfed]);
  }

  /// Tabela 1, em %, pela textura (argila até 15, 16-35, 36-60 e acima de 60 %).
  @override
  TableChoice organicMatter(InterpretationContext context) {
    final clay = context.extended.clayPercent;
    if (clay == null) {
      return unavailable('A classe de MO do Cerrado depende da textura, e o laudo não traz a argila.');
    }
    return surfaceOnly(context, _organicMatter[_textureRow(clay)]);
  }

  /// Tabela 11: a média do S das camadas de 0-20 e 20-40 cm, lida na linha da de 0-20.
  @override
  TableChoice sulfur(InterpretationContext context) {
    if (context.subsoil) {
      return unavailable(
        'O manual classifica o S pela média das camadas de 0 a 20 e de 20 a 40 cm: '
        'a classe aparece na camada de 0 a 20 cm.',
      );
    }
    final subsoil = context.extended.subsoilSulfur;
    if (subsoil == null) {
      return unavailable(
        'O manual classifica o S pela média das camadas de 0 a 20 e de 20 a 40 cm, '
        'e o laudo não traz o S da camada de 20 a 40 cm deste ponto.',
      );
    }
    final surface = context.extended.sulfur!;
    final mean = surface.add(subsoil).divide(JavaDecimal.two);
    return useTableValue(_sulfur, mean, [
      'Média do S de 0 a 20 cm (${InterpretationTexts.decimal(surface)}) e de 20 a 40 cm '
          '(${InterpretationTexts.decimal(subsoil)}), como a Tabela 11 manda.',
    ]);
  }

  /// Tabela 10 (0-20 cm): B por água quente; Cu, Mn e Zn por Mehlich-1. O Fe não tem classe no Anexo 6.
  @override
  TableChoice micronutrient(InterpretedAttribute attribute, InterpretationContext context) {
    final table = _micronutrients[attribute];
    if (table == null) return unavailable(InterpretationTexts.noClassInManual);
    return surfaceOnly(context, table, [_micronutrientExtractors]);
  }
}
