/// Tradução de `SoilCalculationDocumentAssembler.java` (backend, módulo
/// `agrocalculator`).
///
/// Monta o documento do cálculo a partir do snapshot, sem recalcular nada:
/// rótulos do [SnapshotLabels] e a fita como foi gravada. Entra o registro do
/// cálculo como o banco local o guarda (`input`, `result`, `method`...).
///
/// Escala dos números: o Java lê o snapshot com `BigDecimal` e guarda a escala
/// (1,10 continua 1,10). Aqui o texto decimal ("1.10") guarda a escala, o inteiro
/// tem escala 0 e o `double` vindo de `jsonDecode` só sabe a escala mínima
/// (1.10 chega como 1.1): é a única divergência conhecida do CSV local contra o
/// do servidor, e só em zero à direita de número que viajou como número JSON.
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/cation_balance.dart';
import '../enums/liming_crop.dart';
import '../enums/saturation_classes.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import '../model/agronomic_format.dart';
import 'snapshot_labels.dart';
import 'soil_calculation_csv.dart';

abstract final class SoilCalculationDocumentAssembler {
  static final RegExp _decimalText = RegExp(r'^-?\d+(\.\d+)?$');

  /// [calculation]: o registro `soil-calculations` do aparelho.
  static SoilCalculationDocument assemble(Map<String, dynamic> calculation) {
    final method = AgronomicMethod.fromCode(calculation['method'] as String);
    final input = _map(calculation['input']);
    final result = _map(calculation['result']);
    final assumptions = calculation['assumptions'];
    return SoilCalculationDocument(
      id: (calculation['id'] as num).toInt(),
      fieldId: (calculation['fieldId'] as num?)?.toInt(),
      method: method,
      methodName: calculation['methodName'] as String? ?? method.methodName,
      formula: calculation['formula'] as String?,
      source: calculation['source'] as String?,
      assumptions: assumptions is List ? assumptions.whereType<String>().toList() : null,
      reportOrigin: calculation['reportOrigin'] as String?,
      createdAt: DateTime.tryParse((calculation['createdAt'] ?? '') as String),
      inputs: _inputs(method, input),
      results: _results(result),
      steps: _steps(result),
      notes: _notes(result),
    );
  }

  static List<DocumentValue> _inputs(AgronomicMethod method, Map<String, dynamic> input) {
    final values = <DocumentValue>[];
    _addInputs(values, SnapshotLabels.sample, input, method, input);
    _addInputs(values, SnapshotLabels.sample, _map(input['sample']), method, input);
    _addInputs(values, SnapshotLabels.method, input, method, input);
    _addInputs(values, SnapshotLabels.application, _map(input['application']), method, input);
    _addInputs(values, SnapshotLabels.price, _map(input['price']), method, input);
    return values;
  }

  static void _addInputs(
    List<DocumentValue> values,
    List<InputLabel> labels,
    Map<String, dynamic> source,
    AgronomicMethod method,
    Map<String, dynamic> root,
  ) {
    for (final label in labels) {
      final value = source[label.key];
      if (value != null) {
        values.add(DocumentValue(label.label, _inputText(label.key, value, method), _inputUnit(label, source, root)));
      }
    }
  }

  static String _inputText(String key, Object value, AgronomicMethod method) => switch (key) {
    'targetPh' => TargetPh.values.firstWhere((e) => e.code == value.toString()).label,
    'cropCycleType' => SnapshotLabels.cycle[value.toString()] ?? value.toString(),
    'crop' =>
      method == AgronomicMethod.limingAluminumCalciumMagnesium
          ? LimingCrop.fromCode(value.toString()).label
          : Boletim100GypsumCrop.values.firstWhere((e) => e.code == value.toString()).label,
    _ => text(value),
  };

  static String? _inputUnit(InputLabel label, Map<String, dynamic> source, Map<String, dynamic> root) =>
      switch (label.unitSource) {
        UnitSource.none => null,
        UnitSource.fixed => label.fixedUnit,
        // O Al do SMP fica na raiz, com a unidade própria; os teores da amostra, com a da amostra.
        UnitSource.cationUnit => _cationSymbol(source.containsKey('unit') ? source['unit'] : root['aluminumUnit']),
        UnitSource.subsurfaceCalciumUnit => _cationSymbol(root['calciumUnit']),
        UnitSource.clayUnit => root['clayUnit'] == 'G_KG' ? 'g/kg' : '%',
      };

  static String? _cationSymbol(Object? unit) => unit == null ? null : CationUnit.fromCode(unit.toString()).symbol;

  static List<DocumentValue> _results(Map<String, dynamic> result) {
    final values = <DocumentValue>[];
    for (final label in SnapshotLabels.results) {
      final value = _at(result, label.path);
      if (value != null) values.add(DocumentValue(label.label, _resultText(label.path, value), label.unit));
    }
    for (final label in SnapshotLabels.cationBalance) {
      final indicator = _map(result[label.path]);
      if (indicator['value'] != null) values.add(DocumentValue(label.label, _indicatorText(indicator), label.unit));
    }
    return values;
  }

  static String _resultText(String path, Object value) => switch (path) {
    'recommendation' => SnapshotLabels.recommendation[value.toString()] ?? value.toString(),
    'aluminumSaturationClass' => AluminumSaturationClass.values.firstWhere((e) => e.code == value.toString()).description,
    'sodiumSaturationClass' => SodiumSaturationClass.values.firstWhere((e) => e.code == value.toString()).description,
    _ => text(value),
  };

  /// "4,0 (dentro da faixa adequada, 2 a 10)": o valor com a leitura do manual.
  static String _indicatorText(Map<String, dynamic> indicator) {
    final out = StringBuffer(text(indicator['value']!));
    final interpretation = indicator['interpretation'];
    if (interpretation != null) {
      final description = CationBalanceClass.values.firstWhere((e) => e.code == interpretation.toString()).description;
      out.write(' (${description.toLowerCase()}');
      final lower = indicator['adequateLowerBound'];
      final upper = indicator['adequateUpperBound'];
      if (lower != null && upper != null) out.write(', ${text(lower)} a ${text(upper)}');
      out.write(')');
    }
    return out.toString();
  }

  static List<DocumentStep> _steps(Map<String, dynamic> result) {
    final steps = result['steps'];
    if (steps is! List) return const [];
    return [
      for (final raw in steps)
        () {
          final step = _map(raw);
          return DocumentStep(
            _string(step['label']) ?? '',
            _string(step['formula']) ?? '',
            _string(step['substitution']) ?? '',
            step['result'] == null ? null : text(step['result']!),
            _string(step['unit']),
            _string(step['reference']),
          );
        }(),
    ];
  }

  static List<String> _notes(Map<String, dynamic> result) {
    final notes = <String>[];
    for (final key in SnapshotLabels.notes) {
      final value = result[key];
      if (value is List) {
        notes.addAll(value.where((e) => e != null).map((e) => e.toString()));
      } else if (value != null && value.toString().trim().isNotEmpty) {
        notes.add(value.toString());
      }
    }
    return notes;
  }

  /// Número em pt-BR na escala gravada: "1.10" -> "1,10"; 3600 -> "3.600".
  static String text(Object value) {
    final decimal = switch (value) {
      int() => JavaDecimal.fromInt(value),
      double() => JavaDecimal.parse(_plain(value)),
      String() when _decimalText.hasMatch(value) => JavaDecimal.parse(value),
      _ => null,
    };
    if (decimal == null) return value.toString();
    return AgronomicFormat.result(decimal, decimal.scale > 0 ? decimal.scale : 0);
  }

  /// `double.toString()` sem notação científica (1e-7 viraria texto inválido).
  static String _plain(double value) {
    final shortest = value.toString();
    if (!shortest.contains('e') && !shortest.contains('E')) return shortest;
    return value.toStringAsFixed(10).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  static Object? _at(Map<String, dynamic> root, String path) {
    Object? current = root;
    for (final key in path.split('.')) {
      if (current is! Map) return null;
      current = current[key];
    }
    return current;
  }

  static Map<String, dynamic> _map(Object? value) => value is Map ? value.cast<String, dynamic>() : const {};

  static String? _string(Object? value) => value?.toString();
}
