/// Situação da janela de plantio do ZARC, a mesma do web (`EstadoJanelaPlantio`).
/// Faltou dado: o servidor responde 200 com o motivo aqui.
enum PlantingWindowStatus {
  available('AVAILABLE'),
  sourceNotLoaded('SOURCE_NOT_LOADED'),
  cropNotSet('CROP_NOT_SET'),
  cropNotZoned('CROP_NOT_ZONED'),
  municipalityNotFound('MUNICIPALITY_NOT_FOUND'),
  soilDataMissing('SOIL_DATA_MISSING'),
  soilNotZonable('SOIL_NOT_ZONABLE'),
  noWindow('NO_WINDOW'),

  /// Status que o servidor passou a mandar e o app ainda não conhece.
  unknown('');

  const PlantingWindowStatus(this.wire);

  final String wire;

  static PlantingWindowStatus of(String? wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => unknown);
}

const totalDecenda = 36;

const _months = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];
const _periods = ['de 1 a 10', 'de 11 a 20', 'do dia 21 ao fim do mês'];

/// O decêndio (1 a 36) de uma data: dia 1 a 10, 11 a 20, e o resto do mês.
int decendiumOf(DateTime date) {
  final part = date.day <= 10 ? 0 : (date.day <= 20 ? 1 : 2);
  return (date.month - 1) * 3 + part + 1;
}

/// "Novembro, de 11 a 20".
String describeDecendium(int decendium) {
  final i = decendium - 1;
  return '${_months[i ~/ 3]}, ${_periods[i % 3]}';
}

/// O risco em palavras, nunca só em cor.
String riskText(int risk) =>
    risk == 0 ? 'sem indicação de plantio' : 'risco de perda de $risk%';

String riskSentence(int risk) {
  final t = riskText(risk);
  return t[0].toUpperCase() + t.substring(1);
}

String managementText(String? wire) =>
    wire == 'IRRIGADO' ? 'Irrigado' : 'Sequeiro';

/// "Port.398_de_11-11-2026" vira "Portaria 398, de 11/11/2026"; outro formato fica como veio.
String portariaText(String ordinance) {
  final m = RegExp(r'^Port\.(\d+)_de_(\d{2})-(\d{2})-(\d{4})$')
      .firstMatch(ordinance);
  if (m == null) return ordinance;
  return 'Portaria ${int.parse(m[1]!)}, de ${m[2]}/${m[3]}/${m[4]}';
}

String safraText(String safra) =>
    safra == 'PERENE' ? 'cultura perene' : 'safra $safra';

class SoilGroup {
  const SoilGroup(this.code, this.label);

  factory SoilGroup.fromJson(Map<String, dynamic> json) =>
      SoilGroup((json['code'] as num).toInt(), json['label'] as String? ?? '');

  final int code;
  final String label;
}

/// Um grupo de cultivar (ciclo) com o risco de cada um dos 36 decêndios.
class PlantingCycle {
  const PlantingCycle({
    required this.code,
    required this.label,
    required this.risks,
  });

  factory PlantingCycle.fromJson(Map<String, dynamic> json) {
    final raw = (json['decendios'] as List?) ?? const [];
    return PlantingCycle(
      code: (json['cycleCode'] as num).toInt(),
      label: json['cycleLabel'] as String? ?? '',
      risks: [
        for (var i = 0; i < totalDecenda; i++)
          i < raw.length ? (raw[i] as num).toInt() : 0,
      ],
    );
  }

  final int code;
  final String label;
  final List<int> risks;

  /// O risco num decêndio de 1 a 36.
  int riskAt(int decendium) => risks[decendium - 1];

  /// "20% de 11/out a 31/out; 30% até 20/nov": uma faixa por risco seguido. A que
  /// começa logo depois da anterior só diz até quando vai.
  String get rangesText {
    final ranges = <String>[];
    var previousEnd = 0;
    var d = 1;
    while (d <= totalDecenda) {
      final risk = riskAt(d);
      if (risk == 0) {
        d++;
        continue;
      }
      final start = d;
      while (d + 1 <= totalDecenda && riskAt(d + 1) == risk) {
        d++;
      }
      ranges.add(
        start == previousEnd + 1 && previousEnd > 0
            ? '$risk% até ${_endText(d)}'
            : '$risk% de ${_startText(start)} a ${_endText(d)}',
      );
      previousEnd = d;
      d++;
    }
    return ranges.isEmpty ? 'Sem indicação de plantio' : ranges.join('; ');
  }
}

const _daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

String _abbr(int monthIndex) =>
    _months[monthIndex].substring(0, 3).toLowerCase();

String _startText(int decendium) {
  final i = decendium - 1;
  return '${[1, 11, 21][i % 3]}/${_abbr(i ~/ 3)}';
}

String _endText(int decendium) {
  final i = decendium - 1;
  final month = i ~/ 3;
  if (i % 3 < 2) return '${[10, 20][i % 3]}/${_abbr(month)}';
  return month == 1 ? 'fim de fev' : '${_daysInMonth[month]}/${_abbr(month)}';
}

class PlantingCrop {
  const PlantingCrop({
    required this.crop,
    required this.safra,
    required this.ordinance,
    required this.soilGroup,
    required this.cycles,
  });

  factory PlantingCrop.fromJson(Map<String, dynamic> json) => PlantingCrop(
    crop: json['crop'] as String? ?? '',
    safra: json['safra'] as String? ?? '',
    ordinance: json['ordinance'] as String? ?? '',
    soilGroup: SoilGroup.fromJson(
      (json['soilGroup'] as Map).cast<String, dynamic>(),
    ),
    cycles: [
      for (final c in (json['cycles'] as List? ?? const []))
        PlantingCycle.fromJson((c as Map).cast<String, dynamic>()),
    ],
  );

  final String crop;
  final String safra;
  final String ordinance;
  final SoilGroup soilGroup;
  final List<PlantingCycle> cycles;
}

/// A janela de plantio do ZARC do talhão (`JanelaPlantio` do web).
class PlantingWindow {
  const PlantingWindow({
    required this.status,
    required this.cropText,
    required this.municipalityName,
    required this.municipalityUf,
    required this.soilSource,
    required this.crops,
    required this.soilOptions,
    required this.management,
    required this.soilDataGap,
    this.savedSoilCode,
  });

  factory PlantingWindow.fromJson(Map<String, dynamic> json) {
    final city = json['municipality'] as Map?;
    return PlantingWindow(
      status: PlantingWindowStatus.of(json['status'] as String?),
      cropText: json['cropText'] as String?,
      municipalityName: city?['name'] as String?,
      municipalityUf: city?['uf'] as String?,
      soilSource: json['soilSource'] as String?,
      crops: [
        for (final c in (json['crops'] as List? ?? const []))
          PlantingCrop.fromJson((c as Map).cast<String, dynamic>()),
      ],
      soilOptions: [
        for (final s in (json['soilOptions'] as List? ?? const []))
          SoilGroup.fromJson((s as Map).cast<String, dynamic>()),
      ],
      management: (json['profile'] as Map?)?['management'] as String?,
      soilDataGap: json['soilDataGap'] as String?,
      savedSoilCode: ((json['profile'] as Map?)?['soilCode'] as num?)?.toInt(),
    );
  }

  final PlantingWindowStatus status;
  final String? cropText;
  final String? municipalityName;
  final String? municipalityUf;
  final String? soilSource;
  final List<PlantingCrop> crops;
  final List<SoilGroup> soilOptions;
  final String? management;
  final String? soilDataGap;

  /// Grupo de solo já salvo no talhão (`profile.soilCode`), se houver.
  final int? savedSoilCode;

  /// "Uberlândia (MG)".
  String get municipalityText => municipalityName == null
      ? 'Sem município'
      : '$municipalityName ($municipalityUf)';

  /// De onde veio o grupo de solo, na mesma frase do web.
  String get soilOriginText => switch (soilSource) {
    'LAB_REPORT' => 'Calculado do laudo de solo, camada de 0 a 40 cm.',
    'SAVED' => 'Escolhido por você e salvo no talhão.',
    _ => 'Escolhido por você.',
  };

  /// Por que falta o grupo de solo, nas palavras do web.
  String get soilGapText => switch (soilDataGap) {
    'MISSING_FRACTIONS' => 'O laudo de solo do talhão traz a argila, mas não o silte e a areia, que o ZARC usa para saber o grupo de solo desta cultura. Escolha o grupo abaixo.',
    'NO_LAB_TEXTURE' => 'Nenhum laudo deste talhão traz a argila, o silte e a areia que o ZARC usa para saber o grupo de solo (camada de 0 a 40 cm; para os tipos por argila, de 0 a 50 cm). Envie o laudo ou escolha o grupo abaixo.',
    _ => 'Falta o grupo de solo do talhão. O ZARC calcula o grupo pela argila, o silte e a areia do laudo de solo (camada de 0 a 40 cm; para os tipos por argila, de 0 a 50 cm). Envie o laudo ou escolha o grupo abaixo.',
  };
}
