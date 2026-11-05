/// Tradução de `InterpretationContext.java`, `InterpretationTexts.java`,
/// `RegionalInterpretation.java`, `TableChoice.java` e
/// `OrganicMatterConversion.java` (backend).
///
/// - `TableChoice`: a tabela que o manual da região usa para o atributo, ou o
///   motivo de não haver uma (selado: `UseTable` ou `Unavailable`).
/// - `OrganicMatterConversion`: a MO de uma unidade para outra. % e g/dm³ são de
///   volume (Boletim 100, item 3.2: 1 % = 10 g/dm³), dag/kg e g/kg de massa (1
///   dag/kg = 10 g/kg); entre bases supõe densidade 1 e a premissa sai escrita.
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../enums/units.dart';
import '../../model/interpretation_models.dart';

/// `InterpretationContext`: o que a escolha da tabela precisa além do teor.
class InterpretationContext {
  const InterpretationContext(this.subsoil, this.totalCec, this.crop, [this.extended = SoilExtendedContents.none]);

  /// A camada começa em 20 cm ou mais.
  final bool subsoil;

  /// CTC a pH 7 (nula quando falta teor para calculá-la).
  final JavaDecimal? totalCec;
  final String? crop;
  final SoilExtendedContents extended;
}

/// `RegionalInterpretation`: as tabelas de um manual regional (Strategy).
abstract interface class RegionalInterpretation {
  /// O nome completo do manual, com edição, editores, editora e ano.
  String get manual;

  TableChoice calcium(InterpretationContext context);
  TableChoice magnesium(InterpretationContext context);
  TableChoice potassium(InterpretationContext context);
  TableChoice baseSaturation(InterpretationContext context);
  TableChoice aluminumSaturation(InterpretationContext context);
  TableChoice phosphorus(InterpretationContext context);
  TableChoice organicMatter(InterpretationContext context);
  TableChoice sulfur(InterpretationContext context);
  TableChoice micronutrient(InterpretedAttribute attribute, InterpretationContext context);
}

/// `TableChoice`.
sealed class TableChoice {
  const TableChoice();
}

/// `TableChoice.Use`: [valueOverride], quando não nulo, é o número que a região
/// compara no lugar do teor da camada (o S do Cerrado e o P Mehlich-3 do RS e SC).
class UseTable extends TableChoice {
  UseTable(this.table, List<String> assumptions, this.valueOverride) : assumptions = List.unmodifiable(assumptions);

  final InterpretationTable table;
  final List<String> assumptions;
  final JavaDecimal? valueOverride;
}

/// `TableChoice.Unavailable`.
class Unavailable extends TableChoice {
  const Unavailable(this.reason);

  final String reason;
}

TableChoice useTable(InterpretationTable table, [List<String> assumptions = const []]) =>
    UseTable(table, assumptions, null);

TableChoice useTableValue(InterpretationTable table, JavaDecimal value, [List<String> assumptions = const []]) =>
    UseTable(table, assumptions, value);

TableChoice unavailable(String reason) => Unavailable(reason);

/// K numa tabela de Mehlich-1: extrator dito Mehlich-1 classifica sem premissa;
/// não dito (ou camada lida antes da EXT-07) classifica com a premissa; outro
/// extrator fica sem classe.
TableChoice mehlich1Potassium(InterpretationContext context, InterpretationTable table) {
  final extractor = context.extended.potassiumMethod;
  if (extractor == ReportedExtractor.mehlich1) return useTable(table);
  if (extractor == null || extractor == ReportedExtractor.unknown) {
    return useTable(table, [InterpretationTexts.mehlich1]);
  }
  return unavailable(InterpretationTexts.potassiumOtherExtractor(extractor));
}

/// O extrator do P que a camada registrou; nulo (camada antiga) conta como não informado.
ReportedExtractor phosphorusExtractor(InterpretationContext context) =>
    context.extended.phosphorusMethod ?? ReportedExtractor.unknown;

/// A tabela do manual é da camada de 0 a 20 cm: numa camada de subsolo não há classe.
TableChoice surfaceOnly(
  InterpretationContext context,
  InterpretationTable table, [
  List<String> assumptions = const [],
]) => context.subsoil ? unavailable(InterpretationTexts.surfaceOnly) : useTable(table, assumptions);

/// `InterpretationTexts`: motivos e premissas que valem para mais de um manual.
abstract final class InterpretationTexts {
  static const String surfaceOnly =
      'O manual da região só classifica a camada de 0 a 20 cm, e esta começa em 20 cm ou mais.';
  static const String noClassInManual = 'O manual da região não classifica este atributo.';
  static const String mehlich1 =
      'Considera o K extraído por Mehlich-1, o extrator padrão do manual: o laudo não informa o extrator.';
  static const String noPhosphorusExtractor = 'A classe de P depende do extrator, e o laudo não o informa: sem classe.';
  static const String noClayForPhosphorus =
      'A classe de P do manual depende do teor de argila, e o laudo não traz a argila.';
  static const String noCrop =
      'a cultura desta amostra não é conhecida: cadastre a cultura do talhão ou ligue a amostra a ele.';
  static const String noTotalCec = 'A classe de K depende da CTC a pH 7, e falta Ca, Mg, K ou H+Al para calculá-la.';

  /// K por outro extrator que o laudo diz: a tabela do manual é de Mehlich-1.
  static String potassiumOtherExtractor(ReportedExtractor extractor) =>
      'O laudo informa o K por ${name(extractor)}, e a tabela do manual é de Mehlich-1: sem classe.';

  /// P por um extrator que a região não tabela.
  static String phosphorusOtherExtractor(ReportedExtractor extractor, String tabled) =>
      'O laudo informa o P por ${name(extractor)}, e o manual da região só classifica o P por $tabled: sem classe.';

  /// Número com vírgula, sem zeros à direita: "4,5".
  static String decimal(JavaDecimal value) => value.stripTrailingZeros().toPlainString().replaceAll('.', ',');

  static String name(ReportedExtractor extractor) => switch (extractor) {
    ReportedExtractor.resin => 'resina',
    ReportedExtractor.mehlich1 => 'Mehlich-1',
    ReportedExtractor.mehlich3 => 'Mehlich-3',
    ReportedExtractor.bray1 => 'Bray-1',
    ReportedExtractor.other => 'um extrator fora da lista',
    ReportedExtractor.unknown => 'extrator não informado',
  };
}

/// `OrganicMatterConversion`.
abstract final class OrganicMatterConversion {
  static JavaDecimal convert(
    JavaDecimal value,
    InterpretationUnit from,
    InterpretationUnit to,
    List<String> assumptions,
  ) {
    if (from == to) return value;
    final converted = value.multiply(_perHundred(to)).divide(_perHundred(from));
    if (_isVolumeBasis(from) != _isVolumeBasis(to)) {
      assumptions.add(
        'MO do laudo em ${from.symbol} (base de ${_isVolumeBasis(from) ? 'volume' : 'massa'}) '
        'comparada com a tabela em ${to.symbol} supondo densidade do solo 1: '
        '${InterpretationTexts.decimal(value)} ${from.symbol} = ${InterpretationTexts.decimal(converted)} ${to.symbol}.',
      );
    }
    return converted;
  }

  /// % e dag/kg são partes por cem; g/dm³ e g/kg, por mil.
  static JavaDecimal _perHundred(InterpretationUnit unit) =>
      unit == InterpretationUnit.percent || unit == InterpretationUnit.dagKg ? JavaDecimal.one : JavaDecimal.ten;

  static bool _isVolumeBasis(InterpretationUnit unit) =>
      unit == InterpretationUnit.percent || unit == InterpretationUnit.gDm3;
}
