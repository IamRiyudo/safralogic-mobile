import '../../calculator/calculator_inputs.dart' show parseDecimal;
import 'review_models.dart';

/// Regras de apresentação e de montagem do corpo da revisão (`revisao.ts` e
/// `leituraDoLaudo.ts` do web). Nenhuma conta agronômica mora aqui: o app só
/// escolhe o que mostrar e o que enviar; conversão e conferência são do backend.

/// "0,2992", "1.200,5", "5": até [maxDecimals] casas, sem zeros à direita.
String formatReviewNumber(double value, {int maxDecimals = 4}) {
  final fixed = value.abs().toStringAsFixed(maxDecimals);
  final parts = fixed.split('.');
  final whole = parts.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  final decimals = parts.length > 1 ? parts[1].replaceAll(RegExp(r'0+$'), '') : '';
  final sign = value < 0 ? '-' : '';
  return decimals.isEmpty ? '$sign$whole' : '$sign$whole,$decimals';
}

/// Número para o campo de texto: vírgula decimal e sem milhar (o campo recusaria).
String draftText(double? value) {
  if (value == null) return '';
  final whole = value == value.roundToDouble() && value.abs() < 1e15;
  return (whole ? value.toInt().toString() : value.toString()).replaceAll('.', ',');
}

/// O que o agrônomo digitou num campo: o texto e a unidade escolhida.
class Draft {
  const Draft(this.text, this.unit);

  final String text;
  final ReviewUnit? unit;

  Draft copyWith({String? text, ReviewUnit? unit}) => Draft(text ?? this.text, unit ?? this.unit);
}

/// O que a tela mostra de um campo, só com o que o backend devolveu.
class ReviewFieldView {
  const ReviewFieldView({
    required this.field,
    required this.canonicalLabel,
    required this.current,
    required this.asPrinted,
    required this.equivalent,
    required this.original,
    required this.outOfRange,
  });

  final ReviewField field;

  /// Unidade em que o backend grava (a da MO é a que o laudo imprime; a do P, mg/dm³).
  final String canonicalLabel;

  /// O valor atual: como o laudo imprime, quando há leitura; senão, o gravado.
  final ValueInUnit current;
  final bool asPrinted;

  /// O valor gravado, quando a unidade na tela é outra ("= 0,1995 cmolc/dm³").
  final double? equivalent;

  /// O que a IA tinha lido, quando o campo foi corrigido.
  final ValueInUnit? original;
  final OutOfRange? outOfRange;

  String get title => '${field.label} (${field.symbol})';

  Draft get initialDraft => Draft(draftText(current.value), current.unit);

  String describe(ValueInUnit v) {
    final value = v.value;
    if (value == null) return 'em branco';
    final unit = v.unit?.label ?? canonicalLabel;
    return unit.isEmpty ? formatReviewNumber(value) : '${formatReviewNumber(value)} $unit';
  }
}

const _organicMatterUnits = {'G_DM3': 'g/dm³', 'PERCENT': '%', 'G_KG': 'g/kg', 'DAG_KG': 'dag/kg'};

const _rangeAttribute = {
  ReviewField.calcium: 'CALCIUM',
  ReviewField.magnesium: 'MAGNESIUM',
  ReviewField.potassium: 'POTASSIUM',
  ReviewField.sodium: 'SODIUM',
  ReviewField.aluminum: 'ALUMINUM',
  ReviewField.potentialAcidity: 'POTENTIAL_ACIDITY',
  ReviewField.phWater: 'PH_WATER',
  ReviewField.smpIndex: 'SMP_INDEX',
  ReviewField.clay: 'CLAY',
  ReviewField.organicMatter: 'ORGANIC_MATTER',
};

String _canonicalLabel(ReviewField f, SoilLayer layer) {
  if (f == ReviewField.organicMatter) return _organicMatterUnits[layer.organicMatterUnit] ?? '';
  if (f == ReviewField.phosphorus) return layer.phosphorusMethod == null ? '' : 'mg/dm³';
  return f.canonical?.label ?? '';
}

/// Os campos da camada na ordem do laudo.
List<ReviewFieldView> fieldViews(SoilLayer layer) => [for (final f in ReviewField.values) _view(f, layer)];

ReviewFieldView _view(ReviewField f, SoilLayer layer) {
  final stored = layer.values[f];
  final reading = layer.readings[f];
  final edited = layer.edited[f];
  ValueInUnit? original;
  if (edited != null) {
    original = edited.originalReadingValue != null && edited.originalReadingUnit != null
        ? ValueInUnit(edited.originalReadingValue, edited.originalReadingUnit)
        : ValueInUnit(edited.originalValue, f.canonical);
  }
  final range = _rangeAttribute[f];
  return ReviewFieldView(
    field: f,
    canonicalLabel: _canonicalLabel(f, layer),
    current: reading ?? ValueInUnit(stored, f.canonical),
    asPrinted: reading != null,
    equivalent: reading != null && reading.unit != f.canonical ? stored : null,
    original: original,
    outOfRange: range == null ? null : layer.outOfRange.where((o) => o.attribute == range).firstOrNull,
  );
}

/// Texto digitado → mensagem de erro, ou nulo quando está certo (vazio apaga o teor).
String? draftError(String text) {
  final clean = text.trim();
  if (clean.isEmpty) return null;
  final value = parseDecimal(clean);
  if (value == null) return 'Use só números, com vírgula para os decimais.';
  if (value < 0) return 'O teor não pode ser negativo.';
  return null;
}

/// Mudou o número (pelo valor, não pela escala: "5,20" é 5,2) ou a unidade.
bool draftChanged(ReviewFieldView view, Draft draft) {
  final clean = draft.text.trim();
  if (clean.isNotEmpty && parseDecimal(clean) == null) return true;
  final typed = clean.isEmpty ? null : parseDecimal(clean);
  if (typed != view.current.value) return true;
  return typed != null && draft.unit != view.current.unit;
}

/// Corpo do PATCH: só vai o campo que mudou; em branco apaga o teor.
class ReviewBody {
  const ReviewBody({required this.values, required this.units, required this.errors});

  final Map<ReviewField, String?> values;
  final Map<ReviewField, ReviewUnit> units;
  final Map<ReviewField, String> errors;

  bool get valid => errors.isEmpty;
}

ReviewBody buildReviewBody(List<ReviewFieldView> views, Map<ReviewField, Draft> drafts) {
  final values = <ReviewField, String?>{};
  final units = <ReviewField, ReviewUnit>{};
  final errors = <ReviewField, String>{};
  for (final view in views) {
    final draft = drafts[view.field];
    if (draft == null || !draftChanged(view, draft)) continue;
    final error = draftError(draft.text);
    if (error != null) {
      errors[view.field] = error;
      continue;
    }
    final clean = draft.text.trim();
    values[view.field] = clean.isEmpty ? null : clean.replaceFirst(',', '.');
    if (clean.isNotEmpty && draft.unit != null) units[view.field] = draft.unit!;
  }
  return ReviewBody(values: values, units: units, errors: errors);
}

// ---- nomes da linha do laudo ----

/// "0–20 cm", "122913/19" ou "Linha 1".
String layerLabel(SoilLayer c) {
  final depth = c.depthFromCm != null && c.depthToCm != null ? '${c.depthFromCm}–${c.depthToCm} cm' : null;
  if (c.depthFromLink && c.sampleLabel != null) return '${c.sampleLabel}, $depth';
  return depth ?? c.sampleLabel ?? 'Linha ${c.rowIndex + 1}';
}

/// "Camada 0–20 cm" ou "Amostra 122913/19".
String layerTitle(SoilLayer c) {
  if (c.depthFromLink && c.sampleLabel != null) return 'Amostra ${layerLabel(c)}';
  if (c.depthFromCm != null && c.depthToCm != null) return 'Camada ${layerLabel(c)}';
  return c.sampleLabel != null ? 'Amostra ${c.sampleLabel}' : layerLabel(c);
}

/// "Página 1, linha "0-20 cm"": onde, no PDF, está a linha. Nulo se o laudo não guardou.
String? layerOrigin(SoilLayer c) {
  if (c.pageNumber == null && (c.sourceRowLabel == null || c.sourceRowLabel!.isEmpty)) return null;
  final parts = [
    if (c.pageNumber != null) 'Página ${c.pageNumber}',
    if (c.sourceRowLabel != null && c.sourceRowLabel!.isNotEmpty) 'linha "${c.sourceRowLabel}"',
  ];
  return parts.join(', ');
}

/// Laudo com várias amostras sem profundidade (o do Sul): cada uma pode ser de um
/// talhão e precisa ser ligada ao dela.
bool isMultiSample(List<SoilLayer> layers) =>
    layers.length > 1 && layers.any((c) => c.depthFromCm == null || c.depthFromLink);

enum LayerSituation {
  attention('Atenção'),
  matches('Confere'),
  unchecked('Sem conferência');

  const LayerSituation(this.label);
  final String label;
}

/// O resumo da camada vem da conferência do backend: o app não refaz conta.
LayerSituation layerSituation(SoilLayer c) => switch (c.consistency) {
      CheckStatus.divergent || CheckStatus.outOfRange => LayerSituation.attention,
      CheckStatus.ok => LayerSituation.matches,
      _ => LayerSituation.unchecked,
    };

// ---- conferência dos índices ----

class IndexInfo {
  const IndexInfo(this.label, this.symbol, this.unit, this.recheck);

  final String label;
  final String symbol;
  final String unit;
  final String recheck;
}

const indexInfo = {
  'SUM_OF_BASES': IndexInfo('soma de bases (SB)', 'SB', ' cmolc/dm³', 'Releia Ca, Mg e K.'),
  'TOTAL_CEC': IndexInfo('CTC a pH 7 (T)', 'T', ' cmolc/dm³', 'Releia o H+Al e as bases.'),
  'BASE_SATURATION': IndexInfo('saturação por bases (V%)', 'V%', '%', 'Releia as bases e o H+Al.'),
  'ALUMINUM_SATURATION': IndexInfo('saturação por alumínio (m%)', 'm%', '%', 'Releia o alumínio trocável.'),
};

const _rangeNames = {
  'PH_WATER': ('pH em água', 'lido', ''),
  'SMP_INDEX': ('índice SMP', 'lido', ''),
  'CALCIUM': ('cálcio (Ca)', 'lido', ' cmolc/dm³'),
  'MAGNESIUM': ('magnésio (Mg)', 'lido', ' cmolc/dm³'),
  'POTASSIUM': ('potássio (K)', 'lido', ' cmolc/dm³'),
  'SODIUM': ('sódio (Na)', 'lido', ' cmolc/dm³'),
  'ALUMINUM': ('alumínio (Al)', 'lido', ' cmolc/dm³'),
  'POTENTIAL_ACIDITY': ('acidez potencial (H+Al)', 'lida', ' cmolc/dm³'),
  'CLAY': ('argila', 'lida', '%'),
  'TEXTURE_SUM': ('soma de areia, silte e argila', 'lida', '%'),
  'ORGANIC_MATTER': ('matéria orgânica', 'lida', ' g/dm³'),
  'BASE_SATURATION': ('saturação por bases (V%) impressa', 'lida', '%'),
  'ALUMINUM_SATURATION': ('saturação por alumínio (m%) impressa', 'lida', '%'),
};

const _suspectUnits = {'MMOLC_DM3': 'mmolc/dm³', 'MG_DM3': 'mg/dm³', 'G_KG': 'g/kg'};

/// "potássio (K) lido como 117 cmolc/dm³, acima do máximo plausível de 3 cmolc/dm³.
/// O laudo pode estar em mg/dm³."
String describeOutOfRange(OutOfRange v) {
  final (name, read, unit) = _rangeNames[v.attribute] ?? (v.attribute, 'lido', '');
  final above = v.value > v.maximum;
  final limit = above
      ? 'acima do máximo plausível de ${formatReviewNumber(v.maximum)}$unit'
      : 'abaixo do mínimo plausível de ${formatReviewNumber(v.minimum)}$unit';
  final suspects = [for (final u in v.suspectedUnits) _suspectUnits[u] ?? u];
  final advice = suspects.isEmpty ? 'Releia o valor no laudo.' : 'O laudo pode estar em ${_joinOr(suspects)}.';
  return '$name $read como ${formatReviewNumber(v.value)}$unit, $limit. $advice';
}

String _joinOr(List<String> items) =>
    items.length <= 1 ? items.join() : '${items.sublist(0, items.length - 1).join(', ')} ou ${items.last}';

// ---- demais resultados (só leitura) ----

const _extractors = {
  'RESIN': 'Resina',
  'MEHLICH_1': 'Mehlich-1',
  'MEHLICH_3': 'Mehlich-3',
  'BRAY_1': 'Bray-1',
  'OTHER': 'Outro, informado no laudo',
  'UNKNOWN': 'O laudo não informa',
};

/// O que o laudo traz além dos teores de troca, na ordem em que costuma vir.
List<(String, String)> otherResults(SoilLayer c) {
  final out = <(String, String)>[];
  void extractor(String label, String key) {
    final v = c.extras[key];
    if (v is String) out.add((label, _extractors[v] ?? v));
  }

  void amount(String label, String key, String unit) {
    final v = c.extras[key];
    if (v is double) out.add((label, unit == '%' ? '${formatReviewNumber(v, maxDecimals: 3)}%' : '${formatReviewNumber(v, maxDecimals: 3)} $unit'));
  }

  extractor('Extrator do P', 'phosphorusMethod');
  extractor('Extrator do K', 'potassiumMethod');
  amount('pH em CaCl₂', 'phCacl2', '');
  amount('Enxofre (S)', 'sulfur', 'mg/dm³');
  amount('Boro (B)', 'boron', 'mg/dm³');
  amount('Cobre (Cu)', 'copper', 'mg/dm³');
  amount('Ferro (Fe)', 'iron', 'mg/dm³');
  amount('Manganês (Mn)', 'manganese', 'mg/dm³');
  amount('Zinco (Zn)', 'zinc', 'mg/dm³');
  amount('Areia', 'sandPercent', '%');
  amount('Silte', 'siltPercent', '%');
  return [for (final (l, v) in out) (l, v.trim())];
}

// ---- adubação ----

String _doseNumber(double v) => formatReviewNumber(v, maxDecimals: 1);

/// "80 kg/ha", "10 a 20 kg/ha", "até 45 kg/ha" ou "Sem dose".
String doseText(FertilizationDose d) {
  final min = d.minimum;
  final max = d.maximum;
  if (min == null || max == null) return 'Sem dose';
  if (min == max) return '${_doseNumber(min)} kg/ha';
  if (min == 0) return 'até ${_doseNumber(max)} kg/ha';
  return '${_doseNumber(min)} a ${_doseNumber(max)} kg/ha';
}
