/// Tradução de `SouthInterpretation.java` (backend).
///
/// RS e SC: Manual de calagem e adubação para os Estados do Rio Grande do Sul e
/// de Santa Catarina, 11ª ed. (CQFS-RS/SC, SBCS - Núcleo Regional Sul, 2016),
/// cap. 6. Ca e Mg pela Tabela 6.11. O K depende do grupo de exigência da
/// cultura (Tabela 6.7 e Anexo 2) e da classe de CTC a pH 7 (Tabela 6.1):
/// Tabelas 6.8, 6.9 e 6.10. O P, pelas Tabelas 6.3 a 6.6 (Mehlich-3 convertido
/// pela equação do cap. 4). O manual não classifica V% nem m%.
library;

import '../../core/java_decimal.dart';
import '../../enums/field_crop.dart';
import '../../enums/simple_enums.dart';
import '../../enums/units.dart';
import '../../model/interpretation_models.dart';
import 'interpretation_support.dart';

const String _manual =
    'Manual de calagem e adubação para os Estados do Rio Grande do Sul e de Santa Catarina, 11ª ed. (SBCS, Núcleo Regional Sul, 2016)';
const String _book = 'Manual de Calagem e Adubação RS/SC (CQFS-RS/SC, 2016), ';

const List<String> _potassiumTable = ['Tabela 6.8', 'Tabela 6.9', 'Tabela 6.10'];
const List<String> _potassiumClasses = ['Muito baixo', 'Baixo', 'Médio', 'Alto', 'Muito alto'];

/// Tetos das classes de CTC a pH 7 da Tabela 6.1: até 7,5; 7,6 a 15,0; 15,1 a 30,0; acima de 30,0.
final List<JavaDecimal> _cecCeilings = [JavaDecimal.parse('7.5'), JavaDecimal.parse('15.0'), JavaDecimal.parse('30.0')];
const List<String> _cecColumns = [
  'CTC a pH 7 até 7,5',
  'CTC a pH 7 de 7,6 a 15,0',
  'CTC a pH 7 de 15,1 a 30,0',
  'CTC a pH 7 acima de 30,0',
];

/// Tetos em mg de K/dm³ de muito baixo, baixo, médio e alto, por grupo (1 a 3) e coluna de CTC.
const List<List<List<int>>> _potassiumCeilings = [
  [
    [30, 60, 90, 180],
    [45, 90, 135, 270],
    [60, 120, 180, 360],
    [70, 140, 210, 420],
  ],
  [
    [20, 40, 60, 120],
    [30, 60, 90, 180],
    [40, 80, 120, 240],
    [45, 90, 135, 270],
  ],
  [
    [15, 30, 45, 90],
    [20, 40, 60, 120],
    [30, 60, 90, 180],
    [35, 70, 105, 210],
  ],
];

/// Grupo de exigência em K do Anexo 2; algodão e café não estão na lista e ficam de fora.
final Map<FieldCrop, int> _potassiumGroup = {
  for (final crop in const [FieldCrop.potato, FieldCrop.tomato]) crop: 1,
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
    FieldCrop.sunflower,
    FieldCrop.peanut,
    FieldCrop.canola,
    FieldCrop.cassava,
    FieldCrop.citrus,
    FieldCrop.banana,
    FieldCrop.grape,
    FieldCrop.apple,
    FieldCrop.alfalfa,
  ])
    crop: 2,
  for (final crop in const [FieldCrop.sugarcane, FieldCrop.tobacco, FieldCrop.eucalyptus, FieldCrop.yerbaMate]) crop: 3,
};

const List<String> _phosphorusTable = ['Tabela 6.3', 'Tabela 6.4', 'Tabela 6.5'];

/// Tetos em mg de P/dm³ de muito baixo, baixo, médio e alto, por grupo (1 a 3) e classe de argila (1 a 4).
const List<List<List<String>>> _phosphorusCeilings = [
  [
    ['5.0', '10.0', '15.0', '30.0'],
    ['7.0', '14.0', '21.0', '42.0'],
    ['10.0', '20.0', '30.0', '60.0'],
    ['17.0', '34.0', '51.0', '102.0'],
  ],
  [
    ['3.0', '6.0', '9.0', '18.0'],
    ['4.0', '8.0', '12.0', '24.0'],
    ['6.0', '12.0', '18.0', '36.0'],
    ['10.0', '20.0', '30.0', '60.0'],
  ],
  [
    ['1.5', '3.0', '4.5', '9.0'],
    ['2.0', '4.0', '6.0', '12.0'],
    ['3.0', '6.0', '9.0', '18.0'],
    ['5.0', '10.0', '15.0', '30.0'],
  ],
];

final InterpretationTable _irrigatedRicePhosphorus = InterpretationTable.of(
  '${_book}Tabela 6.6 (arroz irrigado, Grupo 4)',
  InterpretationUnit.mgDm3,
  [upTo('Muito baixo', '2.0'), upTo('Baixo', '4.0'), upTo('Médio', '6.0'), upTo('Alto', '12.0'), above('Muito alto')],
);

/// Grupo de exigência em P do Anexo 2; algodão e café não estão na lista.
final Map<FieldCrop, int> _phosphorusGroup = {
  FieldCrop.potato: 1,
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
    FieldCrop.sunflower,
    FieldCrop.peanut,
    FieldCrop.canola,
    FieldCrop.tomato,
    FieldCrop.citrus,
    FieldCrop.banana,
    FieldCrop.grape,
    FieldCrop.apple,
    FieldCrop.alfalfa,
  ])
    crop: 2,
  for (final crop in const [
    FieldCrop.cassava,
    FieldCrop.sugarcane,
    FieldCrop.tobacco,
    FieldCrop.eucalyptus,
    FieldCrop.yerbaMate,
  ])
    crop: 3,
  FieldCrop.irrigatedRice: 4,
};

final InterpretationTable _organicMatter = InterpretationTable.of('${_book}Tabela 6.1', InterpretationUnit.percent, [
  upTo('Baixo', '2.5'),
  upTo('Médio', '5.0'),
  above('Alto'),
]);
final InterpretationTable _sulfur = InterpretationTable.of('${_book}Tabela 6.11', InterpretationUnit.mgDm3, [
  below('Baixo', '2.0'),
  upTo('Médio', '5.0'),
  above('Alto'),
]);
final InterpretationTable _sulfurDemanding = InterpretationTable.of(
  '${_book}Tabela 6.11 (nota 1: culturas exigentes em S)',
  InterpretationUnit.mgDm3,
  [below('Baixo', '2.0'), upTo('Médio', '10.0'), above('Alto')],
);

/// Arroz irrigado, leguminosas (soja, feijão, amendoim, alfafa) e brássicas (canola).
const Set<FieldCrop> _highSulfurCrops = {
  FieldCrop.irrigatedRice,
  FieldCrop.soybean,
  FieldCrop.bean,
  FieldCrop.peanut,
  FieldCrop.alfalfa,
  FieldCrop.canola,
};

const String _micronutrientExtractors =
    'Considera B por água quente e Cu, Zn e Mn pelos '
    'extratores do manual (cap. 4): o laudo não informa o extrator.';
final Map<InterpretedAttribute, InterpretationTable> _micronutrients = {
  InterpretedAttribute.copper: InterpretationTable.of('${_book}Tabela 6.12 (Cu)', InterpretationUnit.mgDm3, [
    below('Baixo', '0.2'),
    upTo('Médio', '0.4'),
    above('Alto'),
  ]),
  InterpretedAttribute.zinc: InterpretationTable.of('${_book}Tabela 6.12 (Zn)', InterpretationUnit.mgDm3, [
    below('Baixo', '0.2'),
    upTo('Médio', '0.5'),
    above('Alto'),
  ]),
  InterpretedAttribute.boron: InterpretationTable.of('${_book}Tabela 6.12 (B)', InterpretationUnit.mgDm3, [
    upTo('Baixo', '0.1'),
    upTo('Médio', '0.3'),
    above('Alto'),
  ]),
  InterpretedAttribute.manganese: InterpretationTable.of('${_book}Tabela 6.12 (Mn)', InterpretationUnit.mgDm3, [
    below('Baixo', '2.5'),
    upTo('Médio', '5.0'),
    above('Alto'),
  ]),
};
final InterpretationTable _calcium = InterpretationTable.of('${_book}Tabela 6.11', InterpretationUnit.cmolcDm3, [
  below('Baixo', '2.0'),
  upTo('Médio', '4.0'),
  above('Alto'),
]);
final InterpretationTable _magnesium = InterpretationTable.of('${_book}Tabela 6.11', InterpretationUnit.cmolcDm3, [
  below('Baixo', '0.5'),
  upTo('Médio', '1.0'),
  above('Alto'),
]);

/// Tabela 6.1 do manual: classe 1 acima de 60 %, 2 de 41 a 60, 3 de 21 a 40, 4 até 20.
int _clayClass(JavaDecimal clay) {
  if (clay.compareTo(JavaDecimal.parse('60')) > 0) return 1;
  if (clay.compareTo(JavaDecimal.parse('40')) > 0) return 2;
  return clay.compareTo(JavaDecimal.parse('20')) > 0 ? 3 : 4;
}

InterpretationTable _phosphorusTableFor(int group, int clayClass) {
  final ceilings = _phosphorusCeilings[group - 1][clayClass - 1];
  return InterpretationTable.of(
    '$_book${_phosphorusTable[group - 1]} (Grupo $group, classe de argila $clayClass)',
    InterpretationUnit.mgDm3,
    [
      upTo(_potassiumClasses[0], ceilings[0]),
      upTo(_potassiumClasses[1], ceilings[1]),
      upTo(_potassiumClasses[2], ceilings[2]),
      upTo(_potassiumClasses[3], ceilings[3]),
      above(_potassiumClasses[4]),
    ],
  );
}

int _cecColumn(JavaDecimal totalCec) {
  for (var column = 0; column < _cecCeilings.length; column++) {
    if (totalCec.compareTo(_cecCeilings[column]) <= 0) return column;
  }
  return _cecCeilings.length;
}

InterpretationTable _potassiumTableFor(int group, int column) {
  final ceilings = _potassiumCeilings[group - 1][column];
  return InterpretationTable.of(
    '$_book${_potassiumTable[group - 1]} (Grupo $group, ${_cecColumns[column]})',
    InterpretationUnit.mgDm3,
    [
      upTo(_potassiumClasses[0], ceilings[0].toString()),
      upTo(_potassiumClasses[1], ceilings[1].toString()),
      upTo(_potassiumClasses[2], ceilings[2].toString()),
      upTo(_potassiumClasses[3], ceilings[3].toString()),
      above(_potassiumClasses[4]),
    ],
  );
}

/// Mehlich-3 vira equivalente Mehlich-1 por PM1 = PM3 / (2 - 0,02 x argila), nota 2 das Tabelas 6.3 a 6.5.
TableChoice _phosphorusValue(InterpretationContext context, ReportedExtractor extractor, InterpretationTable table) {
  if (extractor == ReportedExtractor.mehlich1) return useTable(table);
  final clay = context.extended.clayPercent;
  if (clay == null) {
    return unavailable('O P por Mehlich-3 só vira equivalente Mehlich-1 com a argila, e o laudo não a traz.');
  }
  final printed = context.extended.phosphorus!;
  final equivalent = printed.divideDecimal64(JavaDecimal.two.subtract(JavaDecimal.parse('0.02').multiply(clay)));
  return useTableValue(table, equivalent, [
    'P por Mehlich-3 (${InterpretationTexts.decimal(printed)} mg/dm³) convertido em equivalente Mehlich-1 por '
        'PM1 = PM3 / (2 − 0,02 × argila), como o manual manda.',
  ]);
}

class SouthInterpretation implements RegionalInterpretation {
  const SouthInterpretation();

  @override
  String get manual => _manual;

  @override
  TableChoice calcium(InterpretationContext context) => surfaceOnly(context, _calcium);

  @override
  TableChoice magnesium(InterpretationContext context) => surfaceOnly(context, _magnesium);

  @override
  TableChoice potassium(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    if (context.crop == null || context.crop!.trim().isEmpty) {
      return unavailable(
        'A classe de K no RS e em SC depende do grupo da cultura (Tabela 6.7), e a '
        'cultura desta amostra não é conhecida: cadastre a cultura do talhão ou ligue a amostra a ele.',
      );
    }
    final crop = FieldCrop.match(context.crop);
    if (crop == null) {
      return unavailable(
        'A cultura "${context.crop!.trim()}" não está entre as que a '
        'calculadora reconhece, e a classe de K no RS e em SC depende do grupo dela (Tabela 6.7).',
      );
    }
    final group = _potassiumGroup[crop];
    if (group == null) {
      return unavailable(
        '${crop.label} não está no Anexo 2 do Manual RS/SC, que dá o '
        'grupo de exigência em K de cada cultura.',
      );
    }
    if (context.totalCec == null) return unavailable(InterpretationTexts.noTotalCec);
    return mehlich1Potassium(context, _potassiumTableFor(group, _cecColumn(context.totalCec!)));
  }

  @override
  TableChoice baseSaturation(InterpretationContext context) => unavailable(InterpretationTexts.noClassInManual);

  @override
  TableChoice aluminumSaturation(InterpretationContext context) => unavailable(InterpretationTexts.noClassInManual);

  /// Tabelas 6.3 a 6.6: P por Mehlich-1, pelo grupo da cultura (Tabela 6.2 e Anexo 2) e
  /// pela classe de argila; Mehlich-3 entra convertido pela equação do cap. 4.
  @override
  TableChoice phosphorus(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    final extractor = phosphorusExtractor(context);
    if (extractor != ReportedExtractor.mehlich1 && extractor != ReportedExtractor.mehlich3) {
      return unavailable(
        extractor == ReportedExtractor.unknown
            ? InterpretationTexts.noPhosphorusExtractor
            : InterpretationTexts.phosphorusOtherExtractor(extractor, 'Mehlich-1 (ou Mehlich-3 convertido)'),
      );
    }
    if (context.crop == null || context.crop!.trim().isEmpty) {
      return unavailable(
        'A classe de P no RS e em SC depende do grupo da cultura (Tabela 6.2), e ${InterpretationTexts.noCrop}',
      );
    }
    final crop = FieldCrop.match(context.crop);
    final group = crop == null ? null : _phosphorusGroup[crop];
    if (group == null) {
      return unavailable(
        '${crop?.label ?? 'A cultura "${context.crop!.trim()}"'} não está no Anexo 2 do Manual RS/SC '
        'com grupo de exigência em P: sem classe.',
      );
    }
    if (group == 4) return _phosphorusValue(context, extractor, _irrigatedRicePhosphorus);
    final clay = context.extended.clayPercent;
    if (clay == null) return unavailable(InterpretationTexts.noClayForPhosphorus);
    return _phosphorusValue(context, extractor, _phosphorusTableFor(group, _clayClass(clay)));
  }

  /// Tabela 6.1, em %.
  @override
  TableChoice organicMatter(InterpretationContext context) => surfaceOnly(context, _organicMatter);

  /// Tabela 6.11. Para arroz irrigado, leguminosas, brássicas e liliáceas a nota 1 pede mais
  /// de 10 mg/dm³: o teor crítico é o dobro do das demais culturas.
  @override
  TableChoice sulfur(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    if (context.crop == null || context.crop!.trim().isEmpty) {
      return unavailable(
        'O teor crítico de S no RS e em SC muda com a cultura (nota da Tabela 6.11), '
        'e ${InterpretationTexts.noCrop}',
      );
    }
    final crop = FieldCrop.match(context.crop);
    if (crop == null) {
      return unavailable(
        'A cultura "${context.crop!.trim()}" não está entre as que a '
        'calculadora reconhece, e o teor crítico de S depende dela (nota da Tabela 6.11).',
      );
    }
    return _highSulfurCrops.contains(crop)
        ? useTable(_sulfurDemanding, [
            '${crop.label} está entre as culturas que pedem mais de 10 mg/dm³ de S (nota 1 da Tabela 6.11).',
          ])
        : useTable(_sulfur);
  }

  /// Tabela 6.12 (Cu, Zn, B e Mn). O Fe o manual trata só na recomendação do arroz irrigado.
  @override
  TableChoice micronutrient(InterpretedAttribute attribute, InterpretationContext context) {
    final table = _micronutrients[attribute];
    if (table == null) {
      return unavailable(
        'O manual não classifica o Fe no solo: trata dele só na recomendação do '
        'arroz irrigado (Tabela 6.12, nota 1).',
      );
    }
    return surfaceOnly(context, table, [_micronutrientExtractors]);
  }
}
