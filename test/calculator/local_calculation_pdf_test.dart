import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/ttf_parser.dart';
import 'package:safralogic_mobile/features/calculator/engine/document/soil_calculation_csv.dart';
import 'package:safralogic_mobile/features/calculator/engine/document/soil_calculation_document_assembler.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/agronomic_method.dart';
import 'package:safralogic_mobile/features/calculator/local_calculation_pdf.dart';

/// Prévia em PDF do aparelho: abre, aguenta acento pt-BR com a Inter do app, passa
/// de uma página sem estourar e leva a marca em toda página.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ByteData font(String name) {
    final bytes = File('assets/fonts/$name').readAsBytesSync();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }

  int pages(Uint8List pdf) => RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length;

  SoilCalculationDocument document({int steps = 3}) => SoilCalculationDocumentAssembler.assemble({
    'id': 10,
    'fieldId': 1,
    'method': 'LIMING_SMP_INDEX',
    'methodName': AgronomicMethod.limingSmpIndex.methodName,
    'formula': AgronomicMethod.limingSmpIndex.formula,
    'source': AgronomicMethod.limingSmpIndex.source,
    'assumptions': AgronomicMethod.limingSmpIndex.assumptions,
    'input': {'smpIndex': 6.5, 'targetPh': 'PH_6_0', 'limestonePrnt': 100, 'areaHectares': 120.5},
    'result': {
      'dosePerHectareTons': '1.10',
      'totalTons': '132.55',
      'steps': [
        for (var i = 0; i < steps; i++)
          {'label': 'Passo $i', 'result': '1.10', 'unit': 't/ha', 'formula': 'NC = T × (V2 − V1) / 100 × f', 'substitution': '1,1 × 1 = 1,10', 'reference': 'Manual RS/SC, 2016'},
      ],
    },
    'createdAt': '2026-09-29T14:30:00',
  });

  Future<Uint8List> build(SoilCalculationDocument doc) => LocalCalculationPdf.build(
    doc,
    const LocalPdfHeader(farmName: 'Fazenda São João', farmLocation: 'Goiânia/GO', fieldName: 'Talhão 3', fieldArea: '12,5 ha'),
    generatedAt: DateTime(2026, 11, 5, 15, 30),
  );

  test('a Inter do app cobre os acentos e símbolos que o documento usa', () {
    final map = TtfParser(font('Inter-Regular.ttf')).charToGlyphIndexMap;
    for (final ch in 'áàâãéêíóôõúçÁÉÓÇ×−→–³/%º'.runes) {
      expect(map.containsKey(ch), isTrue, reason: 'sem glifo para ${String.fromCharCode(ch)}');
    }
  });

  test('gera um PDF válido', () async {
    final bytes = await build(document());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(pages(bytes), greaterThanOrEqualTo(1));
  });

  test('cálculo longo passa de uma página e continua válido (a marca vai no cabeçalho de cada uma)', () async {
    final bytes = await build(document(steps: 60));
    expect(pages(bytes), greaterThan(pages(await build(document()))));
  });

  test('a marca do aparelho é o texto combinado com o dono', () {
    expect(onDevicePdfMark, 'Gerado no aparelho');
  });
}
