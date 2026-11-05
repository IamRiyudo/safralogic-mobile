import 'calculator_method.dart';

/// Montagem da entrada de cada método a partir do que foi digitado.
///
/// Porta de `entradas.ts` e `schemas.ts` do web: os mesmos campos, os mesmos
/// limites (que espelham a Bean Validation do backend) e as mesmas mensagens.
/// A conta em si NÃO está aqui: o web não calcula no navegador e o app também
/// não; a entrada montada vai para `/agro-calculations/*`.

/// Um sinal opcional, ao menos um dígito e no máximo um separador decimal
/// (vírgula ou ponto). Nunca os dois: "1.200,5" seria milhar para uns e 1,2 para
/// outros (`DECIMAL_DIGITADO` do web).
final _decimal = RegExp(r'^-?(?:\d+(?:[.,]\d*)?|[.,]\d+)$');

const _formatError = 'Use só números, com vírgula nos decimais';

/// Lê o texto digitado: nulo se vazio ou mal formado (o chamador decide).
double? parseDecimal(String text) {
  final clean = text.trim();
  if (clean.isEmpty || !_decimal.hasMatch(clean)) return null;
  var normalized = clean.replaceFirst(',', '.');
  if (normalized.startsWith('.')) normalized = '0$normalized';
  if (normalized.startsWith('-.')) normalized = '-0${normalized.substring(1)}';
  if (normalized.endsWith('.')) normalized = '${normalized}0';
  return double.tryParse(normalized);
}

/// Número como o agrônomo digitaria: "2,5"; ausente fica em branco, nunca zero.
String asTyped(Object? value) => value == null ? '' : value.toString().replaceAll('.', ',');

/// Campos digitados (texto) e escolhas (código do backend) do formulário.
const numericFields = <String>[
  'calcium',
  'magnesium',
  'potassium',
  'sodium',
  'aluminum',
  'potentialAcidity',
  'targetBaseSaturation',
  'limestonePrnt',
  'incorporationDepthCm',
  'coveredSurfacePercent',
  'areaHectares',
  'smpIndex',
  'clayContent',
  'subsurfaceAluminumSaturation',
  'subsurfaceCalcium',
  'remainingPhosphorus',
  'limingClayContent',
  'maxAluminumSaturation',
  'requiredCalciumMagnesium',
  'organicMatter',
  'limestonePrice',
  'limestoneFreight',
  'gypsumPrice',
  'gypsumFreight',
];

/// Como cada pendência aparece ("Falta informar: PRNT do calcário").
const fieldLabels = <String, String>{
  'calcium': 'cálcio (Ca)',
  'magnesium': 'magnésio (Mg)',
  'potassium': 'potássio (K)',
  'sodium': 'sódio (Na)',
  'aluminum': 'alumínio (Al)',
  'potentialAcidity': 'acidez potencial (H+Al)',
  'targetBaseSaturation': 'saturação desejada (V2)',
  'limestonePrnt': 'PRNT do calcário',
  'incorporationDepthCm': 'profundidade de incorporação (PF)',
  'coveredSurfacePercent': 'superfície coberta (SC)',
  'areaHectares': 'área',
  'smpIndex': 'índice SMP',
  'clayContent': 'teor de argila',
  'subsurfaceAluminumSaturation': 'saturação por alumínio em 20–40 cm',
  'subsurfaceCalcium': 'cálcio em 20–40 cm',
  'remainingPhosphorus': 'P-remanescente (ou a argila de 0–20 cm)',
  'limingClayContent': 'argila de 0–20 cm',
  'maxAluminumSaturation': 'saturação por Al tolerada (mt)',
  'requiredCalciumMagnesium': 'Ca+Mg exigido (X)',
  'organicMatter': 'matéria orgânica (MO)',
  'limestonePrice': 'preço do calcário',
  'limestoneFreight': 'frete do calcário',
  'gypsumPrice': 'preço do gesso',
  'gypsumFreight': 'frete do gesso',
  'targetPh': 'pH desejado',
  'cropCycleType': 'ciclo da cultura',
};

/// O que a cultura do talhão e a região preenchem ao abrir (CALC-09 do web).
class CropSuggestion {
  const CropSuggestion({
    this.targetPh,
    this.targetBaseSaturation,
    this.limingCrop,
    this.maxAluminumSaturation,
    this.requiredCalciumMagnesium,
    this.cropCycleType,
    this.gypsumCrop,
    this.limingSource,
    this.cropLabel,
  });

  final String? targetPh;
  final num? targetBaseSaturation;
  final String? limingCrop;
  final num? maxAluminumSaturation;
  final num? requiredCalciumMagnesium;
  final String? cropCycleType;
  final String? gypsumCrop;
  final String? limingSource;
  final String? cropLabel;

  /// Lê `/agro-calculations/crop-defaults`.
  factory CropSuggestion.fromJson(Map<String, dynamic> json) {
    final liming = json['liming'] is Map ? (json['liming'] as Map).cast<String, dynamic>() : null;
    final gypsum = json['gypsum'] is Map ? (json['gypsum'] as Map).cast<String, dynamic>() : null;
    final row = liming?['limingCrop'] is Map ? (liming!['limingCrop'] as Map).cast<String, dynamic>() : null;
    num? asNum(Object? v) => v is num ? v : (v is String ? num.tryParse(v) : null);
    return CropSuggestion(
      targetPh: liming?['targetPh'] as String?,
      targetBaseSaturation: asNum(liming?['targetBaseSaturation']),
      limingCrop: row?['code'] as String?,
      maxAluminumSaturation: asNum(row?['maxAluminumSaturation']),
      requiredCalciumMagnesium: asNum(row?['requiredCalciumMagnesium']),
      cropCycleType: gypsum?['cropCycleType'] as String?,
      gypsumCrop: gypsum?['boletim100Crop'] as String?,
      limingSource: liming?['source'] as String?,
      cropLabel: json['cropLabel'] as String?,
    );
  }
}

/// Estado inicial: só nasce preenchido o que não depende do laudo nem do
/// calcário (área do talhão, aplicação de referência dos manuais, o que o manual
/// da região afirma para a cultura). PRNT, teores, SMP e argila começam em
/// branco: um número pré-preenchido que se esquece de trocar erra a dose.
Map<String, String> initialValues({
  double? area,
  String? gypsumMethodOfRegion,
  CropSuggestion? crop,
}) {
  final values = <String, String>{for (final f in numericFields) f: ''};
  values['areaHectares'] = area == null ? '' : asTyped(area);
  values['incorporationDepthCm'] = '20';
  values['coveredSurfacePercent'] = '100';
  values['targetBaseSaturation'] = asTyped(crop?.targetBaseSaturation);
  values['maxAluminumSaturation'] = asTyped(crop?.maxAluminumSaturation);
  values['requiredCalciumMagnesium'] = asTyped(crop?.requiredCalciumMagnesium);
  values['unit'] = 'CMOLC_DM3';
  values['targetPh'] = crop?.targetPh ?? '';
  values['clayUnit'] = 'PERCENT';
  values['cropCycleType'] = crop?.cropCycleType ?? '';
  values['calciumUnit'] = 'CMOLC_DM3';
  values['limingClayUnit'] = 'PERCENT';
  values['limingCrop'] = crop?.limingCrop ?? '';
  values['gypsumMethod'] = gypsumMethodOfRegion ?? 'GYPSUM_CLAY_CONTENT';
  values['gypsumCrop'] = crop?.gypsumCrop ?? '';
  return values;
}

/// O que se consegue fazer com o que foi digitado: a entrada pronta para o
/// backend, ou o que falta (sem marcar erro em quem ainda não digitou) e o que
/// está errado (erro por campo).
class CalcAssembly {
  const CalcAssembly({this.body, this.pending = const [], this.errors = const {}});

  final Map<String, dynamic>? body;

  /// Chaves dos campos obrigatórios em branco.
  final List<String> pending;

  /// Mensagem por chave de campo.
  final Map<String, String> errors;

  bool get ready => body != null;

  /// "Falta informar: ..." com os rótulos legíveis.
  List<String> get pendingLabels => [for (final k in pending) fieldLabels[k] ?? k];

  /// Campos com valor a corrigir.
  List<String> get errorLabels => [for (final k in errors.keys) fieldLabels[k] ?? k];
}

const _negativeMessages = <String, String>{
  'calcium': 'O cálcio não pode ser negativo',
  'magnesium': 'O magnésio não pode ser negativo',
  'potassium': 'O potássio não pode ser negativo',
  'sodium': 'O sódio não pode ser negativo',
  'aluminum': 'O alumínio não pode ser negativo',
  'potentialAcidity': 'A acidez potencial (H+Al) não pode ser negativa',
  'clayContent': 'O teor de argila não pode ser negativo',
  'limingClayContent': 'O teor de argila não pode ser negativo',
  'subsurfaceCalcium': 'O cálcio da subsuperfície não pode ser negativo',
};

class _Reader {
  _Reader(this.v);

  final Map<String, String> v;
  final List<String> pending = [];
  final Map<String, String> errors = {};

  String choice(String key) {
    final value = v[key] ?? '';
    if (value.isEmpty) pending.add(key);
    return value;
  }

  /// Lê um número: vazio obrigatório é pendência, mal digitado ou fora do
  /// limite é erro do campo. [gt] é "maior que"; [min] e [max] são inclusivos.
  double? number(
    String key, {
    bool required = false,
    double? min,
    double? max,
    double? gt,
    String? message,
    String? maxMessage,
  }) {
    final text = (v[key] ?? '').trim();
    if (text.isEmpty) {
      if (required) pending.add(key);
      return null;
    }
    final value = parseDecimal(text);
    if (value == null) {
      errors[key] = _formatError;
      return null;
    }
    final below = min != null && value < min;
    final above = max != null && value > max;
    final notAbove = gt != null && value <= gt;
    if (below || above || notAbove) {
      final text = above && maxMessage != null ? maxMessage : message;
      errors[key] = text ?? _negativeMessages[key] ?? _formatError;
      return null;
    }
    return value;
  }

  CalcAssembly finish(Map<String, dynamic> Function() build) {
    final ok = pending.isEmpty && errors.isEmpty;
    return CalcAssembly(body: ok ? build() : null, pending: pending, errors: errors);
  }
}

/// Teor de cátion: obrigatório ou opcional, nunca negativo.
double? _content(_Reader r, String key, {bool required = false}) =>
    r.number(key, required: required, min: 0);

Map<String, dynamic> _sample(
  Map<String, String> v,
  double? ca,
  double? mg,
  double? k,
  double? na,
  double? al,
  double? hAl,
) =>
    {
      'calcium': ca,
      'magnesium': mg,
      'potassium': k,
      // Em branco é null, nunca zero: sem Al o backend não calcula m%.
      'sodium': na,
      'aluminum': al,
      'potentialAcidity': hAl,
      'unit': v['unit'],
    };

class _Sample {
  _Sample(_Reader r, {bool aluminumRequired = false})
      : ca = _content(r, 'calcium', required: true),
        mg = _content(r, 'magnesium', required: true),
        k = _content(r, 'potassium', required: true),
        na = _content(r, 'sodium'),
        al = _content(r, 'aluminum', required: aluminumRequired),
        hAl = _content(r, 'potentialAcidity', required: true),
        v = r.v;

  final double? ca, mg, k, na, al, hAl;
  final Map<String, String> v;

  Map<String, dynamic> toJson() => _sample(v, ca, mg, k, na, al, hAl);
}

/// Calcário e aplicação, comuns às três calagens (CALC-04 e CALC-10).
class _Limestone {
  _Limestone(_Reader r)
      : prnt = r.number('limestonePrnt',
            required: true,
            gt: 0,
            max: 200,
            message: 'O PRNT deve ser maior que zero',
            maxMessage: 'O PRNT deve ser no máximo 200'),
        depth = r.number('incorporationDepthCm',
            required: true,
            min: 5,
            max: 40,
            message: 'A profundidade de incorporação deve estar entre 5 e 40 cm'),
        surface = r.number('coveredSurfacePercent',
            required: true, min: 1, max: 100, message: 'A superfície coberta deve estar entre 1 e 100%'),
        area = r.number('areaHectares', gt: 0, message: 'A área deve ser maior que zero'),
        price = _price(r, 'limestonePrice', 'limestoneFreight');

  final double? prnt, depth, surface, area;
  final Map<String, dynamic>? price;

  Map<String, dynamic> get application => {
        'incorporationDepthCm': depth,
        'coveredSurfacePercent': surface,
      };
}

/// Preço e frete do corretivo: sem preço não há objeto; frete sozinho é erro no
/// preço (`exigirPrecoComFrete` do web).
Map<String, dynamic>? _price(_Reader r, String priceKey, String freightKey) {
  final price = r.number(priceKey, gt: 0, message: 'O preço deve ser maior que zero');
  final freight = r.number(freightKey, min: 0, message: 'O frete não pode ser negativo');
  if (price == null) {
    final hasFreight = (r.v[freightKey] ?? '').trim().isNotEmpty;
    final hasPriceText = (r.v[priceKey] ?? '').trim().isNotEmpty;
    if (hasFreight && !hasPriceText && !r.errors.containsKey(priceKey)) {
      r.errors[priceKey] = 'Informe o preço junto com o frete';
    }
    return null;
  }
  return {'pricePerTon': price, 'freightPerTon': freight};
}

void _putIfNotNull(Map<String, dynamic> map, String key, Object? value) {
  if (value != null) map[key] = value;
}

/// Monta a entrada do [method]. [uf] vai como `stateUf`: o backend avisa quando
/// o método não é o da região.
CalcAssembly assemble(CalcMethod method, Map<String, String> v, {String? uf}) {
  final r = _Reader(v);
  switch (method) {
    case CalcMethod.indices:
    case CalcMethod.balance:
      final s = _Sample(r);
      return r.finish(s.toJson);

    case CalcMethod.limingBase:
      final s = _Sample(r);
      final v2 = r.number('targetBaseSaturation',
          required: true, min: 0, max: 100, message: 'A saturação desejada vai de 0 a 100');
      final l = _Limestone(r);
      return r.finish(() => {
            'sample': s.toJson(),
            'targetBaseSaturation': v2,
            'limestonePrnt': l.prnt,
            'areaHectares': l.area,
            'application': l.application,
            'stateUf': ?uf,
            'price': ?l.price,
          });

    case CalcMethod.limingSmp:
      final smp = r.number('smpIndex',
          required: true, min: 3, max: 8, message: 'Índice SMP fora da faixa possível (3,0 a 8,0)');
      final ph = r.choice('targetPh');
      final mo = r.number('organicMatter', min: 0, max: 100, message: 'A matéria orgânica vai de 0 a 100%');
      final al = _content(r, 'aluminum');
      final l = _Limestone(r);
      return r.finish(() {
        final body = <String, dynamic>{
          'smpIndex': smp,
          'targetPh': ph,
          'limestonePrnt': l.prnt,
          'application': l.application,
          'organicMatterPercent': mo,
          'aluminum': al,
          'aluminumUnit': v['unit'],
        };
        _putIfNotNull(body, 'areaHectares', l.area);
        _putIfNotNull(body, 'stateUf', uf);
        _putIfNotNull(body, 'price', l.price);
        return body;
      });

    case CalcMethod.limingMg:
      final s = _Sample(r, aluminumRequired: true);
      final semY = (v['remainingPhosphorus'] ?? '').trim().isEmpty &&
          (v['limingClayContent'] ?? '').trim().isEmpty;
      final prem = r.number('remainingPhosphorus',
          required: semY, min: 0, max: 60, message: 'O P-remanescente vai de 0 a 60 mg/L');
      final clay = r.number('limingClayContent', min: 0);
      final mt = r.number('maxAluminumSaturation',
          required: true, min: 0, max: 100, message: 'O mt vai de 0 a 100%');
      final x = r.number('requiredCalciumMagnesium',
          required: true,
          gt: 0,
          max: 5,
          message: 'O X deve ser maior que zero',
          maxMessage: 'O X vai até 5 cmolc/dm³');
      final l = _Limestone(r);
      return r.finish(() => {
            'sample': s.toJson(),
            'remainingPhosphorus': prem,
            'clayContent': clay,
            'clayUnit': v['limingClayUnit'],
            'maxAluminumSaturation': mt,
            'requiredCalciumMagnesium': x,
            'limestonePrnt': l.prnt,
            'areaHectares': l.area,
            'application': l.application,
            'crop': (v['limingCrop'] ?? '').isEmpty ? null : v['limingCrop'],
            'stateUf': ?uf,
            'price': ?l.price,
          });

    case CalcMethod.gypsum:
      final boletim = v['gypsumMethod'] == 'GYPSUM_BOLETIM_100';
      final clay = r.number('clayContent', required: true, min: 0);
      final cycle = boletim ? '' : r.choice('cropCycleType');
      final m = r.number('subsurfaceAluminumSaturation',
          min: 0, max: 100, message: 'A saturação por alumínio vai de 0 a 100');
      final ca = r.number('subsurfaceCalcium', min: 0);
      final area = r.number('areaHectares', gt: 0, message: 'A área deve ser maior que zero');
      final price = _price(r, 'gypsumPrice', 'gypsumFreight');
      return r.finish(() {
        final body = <String, dynamic>{
          'clayContent': clay,
          'clayUnit': v['clayUnit'],
          'subsurfaceAluminumSaturation': m,
          'subsurfaceCalcium': ca,
        };
        // O web monta os mesmos campos nos dois manuais (`montarGessagemBoletim100`);
        // só o ciclo (CT 32) e a cultura (Boletim 100) mudam.
        if (boletim) {
          body['crop'] = (v['gypsumCrop'] ?? '').isEmpty ? null : v['gypsumCrop'];
        } else {
          body['cropCycleType'] = cycle;
        }
        body['calciumUnit'] = v['calciumUnit'];
        body['areaHectares'] = area;
        _putIfNotNull(body, 'stateUf', uf);
        _putIfNotNull(body, 'price', price);
        return body;
      });
  }
}
