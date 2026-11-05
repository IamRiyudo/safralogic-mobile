import 'calculator_method.dart';

/// O que a tela mostra de um resultado do backend.
///
/// Porta de `leituras.ts` do web: os números passam como vieram (texto na escala
/// que o backend decidiu, "3.00") e nada é recalculado aqui. Estas funções só
/// escolhem o que vai para o número grande, o que vai para as leituras menores e
/// que frase explica cada um.

/// Uma leitura: rótulo, valor já em texto do backend, unidade e uma nota.
class Reading {
  const Reading(this.label, this.value, {this.unit, this.note});

  final String label;

  /// Texto como veio do backend; nulo quando não há valor (a nota diz o motivo).
  final String? value;
  final String? unit;
  final String? note;
}

/// Um passo da fita de cálculo, pronto do backend, em pt-BR.
class CalcStep {
  const CalcStep({
    required this.label,
    required this.formula,
    required this.substitution,
    this.result,
    this.unit,
    this.reference,
  });

  final String label;
  final String formula;
  final String substitution;
  final String? result;
  final String? unit;
  final String? reference;
}

class CalcReading {
  const CalcReading({
    required this.main,
    required this.secondary,
    required this.warnings,
    required this.steps,
    this.methodName,
    this.methodFormula,
    this.methodSource,
  });

  final Reading main;
  final List<Reading> secondary;
  final List<String> warnings;
  final List<CalcStep> steps;
  final String? methodName;
  final String? methodFormula;
  final String? methodSource;
}

String? _text(Object? v) {
  if (v == null) return null;
  if (v is num) return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  if (v is String && v.isNotEmpty) return v;
  return null;
}

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;

/// "1011.60" vira "1.011,60": as casas decimais são as do backend, com vírgula
/// e ponto de milhar (`formatarDecimal` do web). Sem valor, travessão.
String formatBackendDecimal(Object? value) {
  final text = _text(value);
  if (text == null) return '—';
  final number = num.tryParse(text);
  if (number == null) return '—';
  final dot = text.indexOf('.');
  final decimals = dot < 0 ? 0 : text.length - dot - 1;
  final fixed = number.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final grouped = parts.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  final sign = number < 0 ? '-' : '';
  return decimals == 0 ? '$sign$grouped' : '$sign$grouped,${parts[1]}';
}

/// Número com [places] casas fixas, como o visor (`fixarCasas`); nulo se vazio.
String? fixPlaces(Object? value, int places) {
  final text = _text(value);
  if (text == null) return null;
  final number = num.tryParse(text);
  return number?.toStringAsFixed(places);
}

List<String> _warnings(List<Object?> items) => [
      for (final i in items)
        if (_text(i) != null) _text(i)!,
    ];

const _cmolc = 'cmolc/dm³';
const _noAluminum = 'exige o alumínio trocável no laudo';
const _manualNc = 'NC do manual (0–20 cm, área total)';

List<CalcStep> _steps(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw.whereType<Map>())
      CalcStep(
        label: _text(item['label']) ?? '',
        formula: _text(item['formula']) ?? '',
        substitution: _text(item['substitution']) ?? '',
        result: _text(item['result']),
        unit: _text(item['unit']),
        reference: _text(item['reference']),
      ),
  ];
}

CalcReading _build(
  Map<String, dynamic> r, {
  required Reading main,
  List<Reading> secondary = const [],
  List<String> warnings = const [],
}) {
  final method = _map(r['method']);
  return CalcReading(
    main: main,
    secondary: secondary,
    warnings: warnings,
    steps: _steps(r['steps']),
    methodName: _text(method?['name']),
    methodFormula: _text(method?['formula']),
    methodSource: _text(method?['source']),
  );
}

List<Reading> _costs(Map<String, dynamic>? cost) {
  if (cost == null) return const [];
  return [
    Reading('Custo por hectare', _text(cost['costPerHectare']), unit: 'R\$/ha'),
    Reading(
      'Custo do talhão',
      _text(cost['totalCost']),
      unit: 'R\$',
      note: _text(cost['totalCost']) == null ? 'informe a área' : null,
    ),
    if (_text(cost['effectiveTonCost']) != null)
      Reading(
        'Custo da tonelada efetiva',
        _text(cost['effectiveTonCost']),
        unit: 'R\$/t',
        note: 'compara calcários de PRNT diferentes',
      ),
  ];
}

Reading _fieldTotal(String? total) => Reading(
      'Total do talhão',
      total,
      unit: 't',
      note: total == null ? 'informe a área' : null,
    );

bool _isZero(Object? v) => (num.tryParse(_text(v) ?? '') ?? 1) == 0;

CalcReading _indices(Map<String, dynamic> r) {
  final al = _text(r['aluminumSaturation']);
  final na = _text(r['sodiumSaturation']);
  return _build(
    r,
    main: Reading('Saturação por bases (V)', _text(r['baseSaturation']), unit: '%'),
    secondary: [
      Reading('Soma de bases (SB)', _text(r['sumOfBases']), unit: _cmolc),
      Reading(
        'CTC efetiva (t)',
        _text(r['effectiveCec']),
        unit: _cmolc,
        note: _text(r['effectiveCec']) == null ? _noAluminum : null,
      ),
      Reading('CTC a pH 7 (T)', _text(r['totalCec']), unit: _cmolc),
      Reading(
        'Saturação por alumínio (m)',
        al,
        unit: '%',
        note: al == null ? _noAluminum : _text(r['aluminumSaturationDescription']),
      ),
      Reading(
        'Saturação por sódio (PST)',
        na,
        unit: '%',
        note: na == null ? 'exige o sódio no laudo' : _text(r['sodiumSaturationDescription']),
      ),
    ],
  );
}

const _balanceClass = {
  'BELOW_RANGE': 'abaixo da faixa',
  'ADEQUATE': 'adequado',
  'ABOVE_RANGE': 'acima da faixa',
};

/// "adequado, faixa 2 a 5%" ou "acima da faixa de 2 a 3%"; sem valor, o motivo.
String? _indicatorNote(Map<String, dynamic>? ind, [String unit = '']) {
  if (ind == null) return null;
  final cls = _balanceClass[ind['interpretation']];
  if (_text(ind['value']) == null || cls == null) return _text(ind['reason']);
  final range =
      '${formatBackendDecimal(ind['adequateLowerBound'])} a ${formatBackendDecimal(ind['adequateUpperBound'])}$unit';
  return ind['interpretation'] == 'ADEQUATE' ? '$cls, faixa $range' : '$cls de $range';
}

Reading _indicator(String label, Object? raw, [String? unit]) {
  final ind = _map(raw);
  return Reading(label, _text(ind?['value']), unit: unit, note: _indicatorNote(ind, unit ?? ''));
}

CalcReading _balance(Map<String, dynamic> r) {
  final k = _indicator('K na CTC', r['potassiumSaturation'], '%');
  final cerrado = _map(r['potassiumSaturationCerrado']);
  final cerradoNote = _text(cerrado?['value']) == null ? null : _indicatorNote(cerrado, '%');
  return _build(
    r,
    main: _indicator('Relação Ca/Mg', r['calciumMagnesiumRatio']),
    secondary: [
      _indicator('Relação Ca/K', r['calciumPotassiumRatio']),
      _indicator('Relação Mg/K', r['magnesiumPotassiumRatio']),
      _indicator('Relação (Ca+Mg)/K', r['calciumPlusMagnesiumPotassiumRatio']),
      _indicator('Ca na CTC', r['calciumSaturation'], '%'),
      _indicator('Mg na CTC', r['magnesiumSaturation'], '%'),
      cerradoNote == null
          ? k
          : Reading(k.label, k.value, unit: k.unit, note: '${k.note}; Cerrado (Tabela 5A): $cerradoNote'),
    ],
  );
}

CalcReading _limingBase(Map<String, dynamic> r) => _build(
      r,
      main: Reading(
        'Dose a aplicar',
        _text(r['dosePerHectareTons']),
        unit: 't/ha',
        note: _isZero(r['dosePerHectareTons'])
            ? 'A saturação atual já alcança a desejada: não há calagem a fazer.'
            : null,
      ),
      secondary: [
        _fieldTotal(_text(r['totalTons'])),
        Reading(_manualNc, _text(r['referenceDosePerHectareTons']), unit: 't/ha'),
        Reading('Saturação atual (V1)', _text(r['currentBaseSaturation']), unit: '%'),
        Reading('CTC a pH 7 (T)', _text(r['totalCec']), unit: _cmolc),
        ..._costs(_map(r['cost'])),
      ],
      warnings: _warnings([r['regionWarning']]),
    );

CalcReading _limingSmp(Map<String, dynamic> r) {
  final low = _map(r['lowBuffer']);
  return _build(
    r,
    main: Reading(
      'Dose a aplicar',
      _text(r['dosePerHectareTons']),
      unit: 't/ha',
      note: _isZero(r['dosePerHectareTons'])
          ? 'A tabela não indica calcário para este índice SMP e este pH.'
          : null,
    ),
    secondary: [
      if (low != null)
        Reading(
          'Dose pela MO e pelo Al',
          _text(low['dosePerHectareTons']),
          unit: 't/ha',
          note: 'a do manual para solo arenoso ou pobre em MO',
        ),
      _fieldTotal(_text(r['totalTons'])),
      Reading('Dose da tabela (PRNT 100%)', _text(r['tabulatedDoseTons']), unit: 't/ha'),
      Reading(_manualNc, _text(r['referenceDosePerHectareTons']), unit: 't/ha'),
      ..._costs(_map(r['cost'])),
    ],
    warnings: _warnings([r['regionWarning'], r['lowBufferWarning'], r['noTillWarning']]),
  );
}

CalcReading _limingMg(Map<String, dynamic> r) {
  final source = r['bufferCapacitySource'] == 'REMAINING_PHOSPHORUS' ? 'pelo P-rem' : 'pela argila';
  final cropWarnings = r['cropWarnings'];
  return _build(
    r,
    main: Reading(
      'Dose a aplicar',
      _text(r['dosePerHectareTons']),
      unit: 't/ha',
      note: _isZero(r['dosePerHectareTons'])
          ? 'O Al já está dentro do tolerado pela cultura e o Ca+Mg atende o X: não há calagem a fazer.'
          : null,
    ),
    secondary: [
      _fieldTotal(_text(r['totalTons'])),
      Reading(_manualNc, _text(r['referenceDosePerHectareTons']), unit: 't/ha'),
      Reading('Correção da acidez (CA)', _text(r['acidityCorrectionTons']), unit: 't/ha'),
      Reading('Correção de Ca+Mg (CD)', _text(r['deficiencyCorrectionTons']), unit: 't/ha'),
      Reading('Y $source', _text(r['bufferCapacity'])),
      ..._costs(_map(r['cost'])),
    ],
    warnings: _warnings([r['regionWarning'], ...(cropWarnings is List ? cropWarnings : const [])]),
  );
}

const _gypsumIndication = {
  'RECOMMENDED': 'Gessagem indicada',
  'NOT_RECOMMENDED': 'Gessagem não indicada',
  'UNDETERMINED': 'Indicação indefinida',
};

CalcReading _gypsum(Map<String, dynamic> r) {
  final indicated = r['recommendation'] == 'RECOMMENDED';
  final total = _text(r['totalKg']);
  return _build(
    r,
    main: Reading(
      // A dose sai sempre; o rótulo não pode sugerir aplicar quando não há indicação.
      indicated ? 'Dose de gesso' : 'Dose de gesso, caso decida aplicar',
      _text(r['dosePerHectareKg']),
      unit: 'kg/ha',
      note: '${_gypsumIndication[r['recommendation']] ?? ''}: ${_text(r['recommendationReason']) ?? ''}',
    ),
    secondary: [
      Reading('Total do talhão', total, unit: 'kg', note: total == null ? 'informe a área' : null),
      ..._costs(_map(r['cost'])),
    ],
    warnings: _warnings([r['regionWarning']]),
  );
}

/// Lê a resposta do backend para o [method].
CalcReading readResult(CalcMethod method, Map<String, dynamic> result) => switch (method) {
      CalcMethod.indices => _indices(result),
      CalcMethod.balance => _balance(result),
      CalcMethod.limingBase => _limingBase(result),
      CalcMethod.limingSmp => _limingSmp(result),
      CalcMethod.limingMg => _limingMg(result),
      CalcMethod.gypsum => _gypsum(result),
    };

/// Número que resume cada cálculo gravado: o que o agrônomo procura na lista
/// (`resumo` do `HistoricoCalculos.tsx`).
({String value, String unit}) savedSummary(String method, Map<String, dynamic> result) {
  switch (method) {
    case 'LIMING_BASE_SATURATION':
    case 'LIMING_SMP_INDEX':
    case 'LIMING_ALUMINUM_CALCIUM_MAGNESIUM':
      // Duas casas, como no visor: a tabela do SMP grava 1.1, e o agrônomo leu 1,10.
      return (
        value: formatBackendDecimal(fixPlaces(result['dosePerHectareTons'], 2)),
        unit: 't/ha de calcário',
      );
    case 'GYPSUM_CLAY_CONTENT':
    case 'GYPSUM_BOLETIM_100':
      return (value: formatBackendDecimal(_text(result['dosePerHectareKg'])), unit: 'kg/ha de gesso');
    case 'CATION_BALANCE':
      final ratio = _map(result['calciumMagnesiumRatio']);
      return (value: formatBackendDecimal(fixPlaces(ratio?['value'], 1)), unit: 'de relação Ca/Mg');
    default:
      return (value: formatBackendDecimal(_text(result['baseSaturation'])), unit: '% de saturação por bases');
  }
}
