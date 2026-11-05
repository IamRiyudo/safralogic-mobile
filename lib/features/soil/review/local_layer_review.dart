import '../../common/user_error.dart';
import 'review_models.dart';

/// Miligramas por dm³ equivalentes a 1 cmolc/dm³ de cada cátion
/// (`ExchangeableCation`, backend): massa molar sobre a valência, vezes 10.
const _milligramsPerCmolc = {
  ReviewField.calcium: 200.4,
  ReviewField.magnesium: 121.5,
  ReviewField.potassium: 391.0,
  ReviewField.sodium: 229.9,
  ReviewField.aluminum: 89.9,
};

/// Casas decimais e dígitos inteiros que a coluna de cada campo guarda
/// (`EditableLayerField`, backend).
const _storage = {
  ReviewField.calcium: (precision: 12, scale: 4),
  ReviewField.magnesium: (precision: 12, scale: 4),
  ReviewField.potassium: (precision: 12, scale: 4),
  ReviewField.sodium: (precision: 12, scale: 4),
  ReviewField.aluminum: (precision: 12, scale: 4),
  ReviewField.potentialAcidity: (precision: 12, scale: 4),
  ReviewField.clay: (precision: 6, scale: 3),
  ReviewField.phWater: (precision: 4, scale: 2),
  ReviewField.smpIndex: (precision: 4, scale: 2),
  ReviewField.organicMatter: (precision: 8, scale: 3),
  ReviewField.phosphorus: (precision: 10, scale: 3),
};

/// O resultado de uma correção feita no aparelho: a camada como deve aparecer e
/// o corpo do `PATCH` que o servidor vai receber.
class LayerCorrection {
  const LayerCorrection({required this.layer, required this.body});

  final Map<String, dynamic> layer;
  final Map<String, dynamic> body;
}

/// A revisão da camada feita no aparelho (`LayerReviewer` e
/// `LayerReadingConverter` do backend): converte o teor para a unidade
/// canônica, guarda o original da primeira correção e desfaz a edição quando o
/// valor volta ao lido.
///
/// Não refaz a conferência dos índices, as faixas plausíveis nem a classe da
/// camada: isso é do servidor e chega na resposta do `PATCH`. Até lá, a camada
/// guarda `pendingEdits`, o que ainda não subiu, para cada `PATCH` levar tudo
/// que foi tocado: o motor junta pedidos seguidos do mesmo caminho trocando o
/// corpo inteiro, e um campo omitido se perderia.
LayerCorrection correctLayer(
  Map<String, dynamic> layer, {
  required Map<ReviewField, String?> values,
  required Map<ReviewField, ReviewUnit> units,
}) {
  final next = Map<String, dynamic>.of(layer);
  for (final field in units.keys) {
    if (!values.containsKey(field)) throw userError('Unidade informada para um campo que não foi enviado.');
  }
  final edited = <String, Map<String, dynamic>>{
    for (final e in (layer['editedFields'] as List? ?? const []).whereType<Map>())
      e['field'] as String: Map<String, dynamic>.of(e.cast<String, dynamic>()),
  };
  final readings = <String, Map<String, dynamic>>{
    for (final r in (layer['readings'] as List? ?? const []).whereType<Map>())
      r['field'] as String: Map<String, dynamic>.of(r.cast<String, dynamic>()),
  };
  final pending = <String, Map<String, dynamic>>{
    for (final e in (layer['pendingEdits'] as Map? ?? const {}).entries)
      e.key as String: Map<String, dynamic>.of((e.value as Map).cast<String, dynamic>()),
  };

  for (final entry in values.entries) {
    final field = entry.key;
    final unit = units[field];
    final typed = entry.value == null ? null : double.tryParse(entry.value!.trim().replaceAll(',', '.'));
    if (entry.value != null && typed == null) throw userError('O valor de ${field.label} não é um número.');
    final canonical = typed == null ? null : _toCanonical(field, typed, unit);
    _requireStorable(field, canonical);

    final original = layer[field.jsonKey];
    final firstCorrection = !edited.containsKey(field.code);
    final before = firstCorrection ? _number(original) : _number(edited[field.code]!['originalValue']);
    final printedBefore = readings[field.code];
    Map<String, dynamic>? current = typed != null && unit != null
        ? {'field': field.code, 'value': typed, 'unit': unit.code}
        : null;

    if (_same(before, canonical)) {
      final restored = edited.remove(field.code);
      current ??= restored == null || restored['originalReadingValue'] == null
          ? (firstCorrection ? printedBefore : null)
          : {
              'field': field.code,
              'value': restored['originalReadingValue'],
              'unit': restored['originalReadingUnit'],
            };
    } else {
      edited[field.code] = {
        'field': field.code,
        'originalValue': before,
        if (firstCorrection && printedBefore != null) ...{
          'originalReadingValue': printedBefore['value'],
          'originalReadingUnit': printedBefore['unit'],
        } else ...{
          'originalReadingValue': edited[field.code]?['originalReadingValue'],
          'originalReadingUnit': edited[field.code]?['originalReadingUnit'],
        },
      };
    }
    if (current != null) {
      readings[field.code] = current;
    } else {
      readings.remove(field.code);
    }
    next[field.jsonKey] = canonical;
    pending[field.code] = {'value': entry.value, 'unit': unit?.code};
  }

  next['editedFields'] = edited.values.toList();
  next['readings'] = readings.values.toList();
  next['pendingEdits'] = pending;
  return LayerCorrection(
    layer: next,
    body: {
      'values': {for (final e in pending.entries) e.key: e.value['value']},
      'units': {
        for (final e in pending.entries)
          if (e.value['unit'] != null) e.key: e.value['unit'],
      },
    },
  );
}

double _toCanonical(ReviewField field, double value, ReviewUnit? unit) {
  if (value < 0) throw userError('O valor de ${field.label} não pode ser negativo.');
  if (unit == null) return value;
  if (!field.units.contains(unit)) throw userError('A unidade ${unit.label} não vale para ${field.label}.');
  final converted = switch (unit) {
    ReviewUnit.mmolc => value * 0.1,
    ReviewUnit.mgDm3 => value / _milligramsPerCmolc[field]!,
    ReviewUnit.gKg => value * 0.1,
    _ => value,
  };
  return _round(converted, 4);
}

void _requireStorable(ReviewField field, double? value) {
  if (value == null) return;
  final storage = _storage[field]!;
  if (value < 0) throw userError('O valor de ${field.label} não pode ser negativo.');
  final text = _round(value, 10).toString();
  final parts = text.split('.');
  final decimals = parts.length > 1 ? parts[1].replaceAll(RegExp(r'0+$'), '') : '';
  if (decimals.length > storage.scale) {
    throw userError('Informe ${field.label} com no máximo ${storage.scale} casas decimais.');
  }
  final digits = parts.first.replaceAll('-', '').replaceFirst(RegExp(r'^0+(?=\d)'), '').length;
  if (digits > storage.precision - storage.scale) {
    throw userError('O valor de ${field.label} é grande demais para um laudo.');
  }
}

double _round(double value, int places) => double.parse(value.toStringAsFixed(places));

double? _number(Object? value) => value is num ? value.toDouble() : null;

bool _same(double? a, double? b) => a == null || b == null ? a == b : (a - b).abs() < 1e-9;
