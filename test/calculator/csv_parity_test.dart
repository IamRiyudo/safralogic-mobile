import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/document/soil_calculation_csv.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/agronomic_method.dart';

import 'support/fixtures.dart';

/// CSV do histórico de cálculos (`SoilCalculationCsv`): o texto idêntico ao do
/// Java, byte a byte (BOM, separador, CRLF, aspas, apóstrofo contra fórmula).
/// Vetores do `CsvVectorsTest`, no backend.
void main() {
  final cases = ((jsonDecode(readFixture('csv.json')) as Map)['cases'] as List).cast<Map<String, dynamic>>();

  List<DocumentValue> values(Object? raw) => [
    for (final v in (raw as List).cast<Map<String, dynamic>>())
      DocumentValue(v['label'] as String, v['value'] as String, v['unit'] as String?),
  ];

  SoilCalculationDocument document(Map<String, dynamic> d) => SoilCalculationDocument(
    id: (d['id'] as num).toInt(),
    method: AgronomicMethod.fromCode(d['method'] as String),
    methodName: d['methodName'] as String,
    assumptions: (d['assumptions'] as List?)?.cast<String>(),
    reportOrigin: d['reportOrigin'] as String?,
    createdAt: d['createdAt'] == null ? null : DateTime.parse(d['createdAt'] as String),
    inputs: values(d['inputs']),
    results: values(d['results']),
    steps: [
      for (final s in (d['steps'] as List).cast<Map<String, dynamic>>())
        DocumentStep(s['label'] as String, 'f', 's', s['result'] as String?, s['unit'] as String?, null),
    ],
    notes: (d['notes'] as List).cast<String>(),
  );

  test('${cases.length} CSVs idênticos ao do Java', () {
    final failures = <String>[];
    for (final c in cases) {
      final documents = [for (final d in (c['documents'] as List).cast<Map<String, dynamic>>()) document(d)];
      final actual = SoilCalculationCsv.text(documents);
      if (actual != c['expected']) failures.add('${c['name']}');
    }
    expect(cases, isNotEmpty);
    expect(failures, isEmpty, reason: failures.take(5).join(', '));
  });

  test('os bytes começam com o BOM UTF-8 e usam CRLF', () {
    final bytes = SoilCalculationCsv.write(const []);
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(bytes.sublist(3)), '"Data";"Cálculo";"Método";"Tipo";"Campo";"Valor";"Unidade"\r\n');
  });

  test('OWASP: célula que começa com fórmula ganha apóstrofo; número pt-BR passa', () {
    expect(SoilCalculationCsv.cell('=SOMA(A1)'), '"\'=SOMA(A1)"');
    expect(SoilCalculationCsv.cell('-2,5'), '"-2,5"');
    expect(SoilCalculationCsv.cell('Dose "alta"'), '"Dose ""alta"""');
  });
}
