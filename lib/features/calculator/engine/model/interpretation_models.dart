/// Tradução dos modelos de interpretação do solo (backend, `domain/model`):
/// `InterpretationTable`, `AttributeInterpretation`, `SoilInterpretation`,
/// `SoilInterpretationRequest`, `SoilExtendedContents` e `PrintedContent`.
///
/// Só estruturas e a classificação por faixa; as fontes (manuais regionais)
/// estão nas tabelas de `service/interpretation`.
library;

import '../core/java_decimal.dart';
import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import '../enums/units.dart';

/// `InterpretationTable.Band`: rótulo, teto e se o teto pertence à faixa.
class Band {
  const Band(this.label, this.ceiling, this.ceilingIncluded);

  final String label;
  final JavaDecimal? ceiling;
  final bool ceilingIncluded;
}

/// Faixa que vai até o teto, inclusive (`upTo`).
Band upTo(String label, String ceiling) => Band(label, JavaDecimal.parse(ceiling), true);

/// Faixa que vai até o teto, exclusive (`below`).
Band below(String label, String ceiling) => Band(label, JavaDecimal.parse(ceiling), false);

/// Última faixa, aberta (`above`).
Band above(String label) => Band(label, null, false);

/// `InterpretationTable`: tabela de classes de um manual, na unidade dele.
class InterpretationTable {
  factory InterpretationTable(String source, InterpretationUnit unit, List<Band> bands) {
    if (bands.length < 2 ||
        bands.last.ceiling != null ||
        bands.sublist(0, bands.length - 1).any((band) => band.ceiling == null)) {
      throw ArgumentError('Tabela $source: só a última faixa fica aberta');
    }
    return InterpretationTable._(source, unit, List.unmodifiable(bands));
  }

  const InterpretationTable._(this.source, this.unit, this.bands);

  /// `InterpretationTable.of(source, unit, bands...)`.
  static InterpretationTable of(String source, InterpretationUnit unit, List<Band> bands) =>
      InterpretationTable(source, unit, bands);

  final String source;
  final InterpretationUnit unit;
  final List<Band> bands;

  /// Índice (a partir de 0) da faixa do valor.
  int classify(JavaDecimal value) {
    for (var index = 0; index < bands.length - 1; index++) {
      final band = bands[index];
      final comparison = value.compareTo(band.ceiling!);
      if (comparison < 0 || (comparison == 0 && band.ceilingIncluded)) return index;
    }
    return bands.length - 1;
  }

  List<String> get scale => [for (final band in bands) band.label];
}

/// `AttributeInterpretation`.
class AttributeInterpretation {
  const AttributeInterpretation(
    this.attribute,
    this.status,
    this.value,
    this.unit,
    this.className,
    this.position,
    this.scale,
    this.source,
    this.assumptions,
    this.reason,
  );

  /// `AttributeInterpretation.available`.
  factory AttributeInterpretation.available(
    InterpretedAttribute attribute,
    JavaDecimal value,
    InterpretationTable table,
    List<String> assumptions,
  ) {
    final index = table.classify(value);
    return AttributeInterpretation(
      attribute,
      InterpretationStatus.available,
      value,
      table.unit,
      table.scale[index],
      index + 1,
      table.scale,
      table.source,
      List.unmodifiable(assumptions),
      null,
    );
  }

  /// `AttributeInterpretation.notAvailable`.
  factory AttributeInterpretation.notAvailable(
    InterpretedAttribute attribute,
    JavaDecimal? value,
    InterpretationUnit? unit,
    String reason,
  ) => AttributeInterpretation(
    attribute,
    InterpretationStatus.notAvailable,
    value,
    unit,
    null,
    null,
    const [],
    null,
    const [],
    reason,
  );

  final InterpretedAttribute attribute;
  final InterpretationStatus status;
  final JavaDecimal? value;
  final InterpretationUnit? unit;
  final String? className;
  final int? position;
  final List<String> scale;
  final String? source;
  final List<String> assumptions;
  final String? reason;
}

/// `SoilInterpretation`.
class SoilInterpretation {
  SoilInterpretation(this.region, this.manual, List<AttributeInterpretation> attributes)
    : attributes = List.unmodifiable(attributes);

  final SoilRegion region;
  final String? manual;
  final List<AttributeInterpretation> attributes;
}

/// `PrintedContent`: o teor como o laudo o imprime.
class PrintedContent {
  const PrintedContent(this.value, this.unit);

  final JavaDecimal? value;
  final InterpretationUnit unit;
}

/// `SoilExtendedContents`: o que a EXT-07 trouxe (argila, extratores, P, MO, S e micros).
class SoilExtendedContents {
  const SoilExtendedContents({
    this.clayPercent,
    this.phosphorus,
    this.phosphorusMethod,
    this.potassiumMethod,
    this.organicMatter,
    this.organicMatterUnit,
    this.sulfur,
    this.subsoilSulfur,
    this.boron,
    this.copper,
    this.iron,
    this.manganese,
    this.zinc,
  });

  static const SoilExtendedContents none = SoilExtendedContents();

  final JavaDecimal? clayPercent;
  final JavaDecimal? phosphorus;
  final ReportedExtractor? phosphorusMethod;
  final ReportedExtractor? potassiumMethod;
  final JavaDecimal? organicMatter;
  final InterpretationUnit? organicMatterUnit;
  final JavaDecimal? sulfur;
  final JavaDecimal? subsoilSulfur;
  final JavaDecimal? boron;
  final JavaDecimal? copper;
  final JavaDecimal? iron;
  final JavaDecimal? manganese;
  final JavaDecimal? zinc;
}

/// `SoilInterpretationRequest`.
class SoilInterpretationRequest {
  const SoilInterpretationRequest({
    required this.region,
    this.depthFromCm,
    this.crop,
    this.calcium,
    this.magnesium,
    this.potassium,
    this.sodium,
    this.aluminum,
    this.potentialAcidity,
    this.printed = const {},
    this.extended = SoilExtendedContents.none,
  });

  final SoilRegion region;
  final int? depthFromCm;
  final String? crop;
  final JavaDecimal? calcium;
  final JavaDecimal? magnesium;
  final JavaDecimal? potassium;
  final JavaDecimal? sodium;
  final JavaDecimal? aluminum;
  final JavaDecimal? potentialAcidity;
  final Map<InterpretedAttribute, PrintedContent> printed;
  final SoilExtendedContents extended;
}
