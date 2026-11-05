import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/document/snapshot_labels.dart';
import 'package:safralogic_mobile/features/calculator/engine/document/soil_calculation_csv.dart';
import 'package:safralogic_mobile/features/calculator/engine/document/soil_calculation_document_assembler.dart';

/// Paridade do documento do cálculo gravado. Oráculo: os casos do
/// `SoilCalculationDocumentAssemblerTest` do backend (SMP 6,5, pH 6,0, PRNT 100,
/// 120,5 ha -> 1,10 t/ha e 132,55 t; gesso do Boletim 100 com 3.600 kg/ha), com
/// os mesmos rótulos, unidades e textos esperados lá.
void main() {
  Map<String, dynamic> smp({List<String>? assumptions, String? origin}) => {
    'id': 10,
    'fieldId': 1,
    'method': 'LIMING_SMP_INDEX',
    'methodName': 'Calagem pelo índice SMP',
    'formula': 'NC tabelada',
    'source': 'Manual RS/SC, 2016',
    'input': {
      'smpIndex': 6.5,
      'targetPh': 'PH_6_0',
      'limestonePrnt': 100,
      'areaHectares': 120.5,
      'application': {'incorporationDepthCm': 20, 'coveredSurfacePercent': 100},
    },
    'result': {
      'steps': [
        {'label': 'Dose da Tabela 5.2', 'result': '1.1', 'unit': 't/ha (PRNT 100%)', 'formula': 'dose tabelada', 'substitution': 'SMP 6,5 → linha 6,5; pH em água 6,0 → 1,1', 'reference': 'Tabela 5.2 (Manual RS/SC, 2016)'},
        {'label': 'Dose para o PRNT informado', 'result': '1.10', 'unit': 't/ha', 'formula': 'NC = dose tabelada × f', 'substitution': '1,1 × 1 = 1,10', 'reference': 'Manual RS/SC, 2016'},
        {'label': 'Total para a área', 'result': '132.55', 'unit': 't', 'formula': 'Total = dose aplicada × área', 'substitution': '1,10 × 120,5 = 132,55', 'reference': null},
      ],
      'dosePerHectareTons': '1.10',
      'totalTons': '132.55',
      'lowBufferWarning': 'Índice SMP acima de 6,3: a tabela pode subestimar a dose.',
      'noTillWarning': null,
    },
    'assumptions': assumptions,
    'reportOrigin': origin,
    'createdAt': '2026-09-29T14:30:00',
  };

  test('entradas saem com rótulo pt-BR e unidade', () {
    final doc = SoilCalculationDocumentAssembler.assemble(smp(assumptions: ['premissa']));
    expect([for (final v in doc.inputs) '${v.label}|${v.value}|${v.unit}'], [
      'Índice SMP|6,5|null',
      'pH em água desejado|6,0|null',
      'PRNT do calcário|100|%',
      'Área|120,5|ha',
      'Profundidade de incorporação (PF)|20|cm',
      'Superfície coberta (SC)|100|%',
    ]);
  });

  test('resultados mantêm a escala gravada (1,10 e não 1,1)', () {
    final doc = SoilCalculationDocumentAssembler.assemble(smp(assumptions: ['premissa']));
    expect([for (final v in doc.results) '${v.label}|${v.value}|${v.unit}'], [
      'Dose de calcário a aplicar|1,10|t/ha',
      'Calcário para a área|132,55|t',
    ]);
  });

  test('fita, observações e cabeçalho vêm do snapshot', () {
    final doc = SoilCalculationDocumentAssembler.assemble(
      smp(assumptions: ['Premissa do dia'], origin: 'laudo.pdf, Lab X, camada de 0 a 20 cm'),
    );
    expect(doc.steps, hasLength(3));
    expect(doc.steps[1].result, '1,10');
    expect(doc.steps[1].substitution, '1,1 × 1 = 1,10');
    expect(doc.steps[2].reference, isNull);
    expect(doc.notes, ['Índice SMP acima de 6,3: a tabela pode subestimar a dose.']);
    expect(doc.assumptions, ['Premissa do dia']);
    expect(doc.reportOrigin, 'laudo.pdf, Lab X, camada de 0 a 20 cm');
    expect(doc.methodName, 'Calagem pelo índice SMP');
  });

  test('gravado antes da CALC-11: sem premissas nem origem, nada é inventado', () {
    final doc = SoilCalculationDocumentAssembler.assemble(smp());
    expect(doc.assumptions, isNull);
    expect(doc.reportOrigin, isNull);
  });

  test('gesso do Boletim 100: unidade da argila e do cálcio, recomendação legível', () {
    final doc = SoilCalculationDocumentAssembler.assemble({
      'id': 9,
      'method': 'GYPSUM_BOLETIM_100',
      'input': {'clayContent': 60, 'clayUnit': 'PERCENT', 'crop': 'COFFEE', 'subsurfaceCalcium': 0.3, 'calciumUnit': 'CMOLC_DM3'},
      'result': {'recommendation': 'RECOMMENDED', 'recommendationReason': 'Cálcio de 3 mmolc/dm³ na subsuperfície.', 'dosePerHectareKg': 3600},
    });
    expect([for (final v in doc.inputs) '${v.label}|${v.value}|${v.unit}'], [
      'Argila (20–40 cm)|60|%',
      'Cultura|Café|null',
      'Cálcio em 20–40 cm|0,3|cmolc/dm³',
    ]);
    expect([for (final v in doc.results) '${v.label}|${v.value}|${v.unit}'], [
      'Gesso|indicado|null',
      'Dose de gesso a aplicar|3.600|kg/ha',
    ]);
    expect(doc.notes, ['Cálcio de 3 mmolc/dm³ na subsuperfície.']);
  });

  test('limite conhecido: número JSON que perdeu o zero à direita volta sem ele', () {
    expect(SoilCalculationDocumentAssembler.text(1.10), '1,1');
    expect(SoilCalculationDocumentAssembler.text('1.10'), '1,10');
    expect(SoilCalculationDocumentAssembler.text(3600), '3.600');
  });

  test('CSV do histórico idêntico ao que o Java escreve para o mesmo cálculo', () {
    final doc = SoilCalculationDocumentAssembler.assemble(smp(assumptions: ['p']));
    final csv = SoilCalculationCsv.text([doc]);
    const key = '"29/09/2026 14:30";"10";"Calagem pelo índice SMP"';
    expect(csv, '\u{FEFF}"Data";"Cálculo";"Método";"Tipo";"Campo";"Valor";"Unidade"\r\n'
        '$key;"origem";"Laudo de origem";"Teores digitados na calculadora, sem laudo vinculado";""\r\n'
        '$key;"entrada";"Índice SMP";"6,5";""\r\n'
        '$key;"entrada";"pH em água desejado";"6,0";""\r\n'
        '$key;"entrada";"PRNT do calcário";"100";"%"\r\n'
        '$key;"entrada";"Área";"120,5";"ha"\r\n'
        '$key;"entrada";"Profundidade de incorporação (PF)";"20";"cm"\r\n'
        '$key;"entrada";"Superfície coberta (SC)";"100";"%"\r\n'
        '$key;"resultado";"Dose de calcário a aplicar";"1,10";"t/ha"\r\n'
        '$key;"resultado";"Calcário para a área";"132,55";"t"\r\n'
        '$key;"passo da fita";"Dose da Tabela 5.2";"1,1";"t/ha (PRNT 100%)"\r\n'
        '$key;"passo da fita";"Dose para o PRNT informado";"1,10";"t/ha"\r\n'
        '$key;"passo da fita";"Total para a área";"132,55";"t"\r\n'
        '$key;"observação";"Observação";"Índice SMP acima de 6,3: a tabela pode subestimar a dose.";""\r\n');
    expect(utf8.encode(csv).take(3), [0xEF, 0xBB, 0xBF]);
  });

  test('toda chave de entrada dos pedidos tem rótulo', () {
    final known = {
      for (final l in [...SnapshotLabels.sample, ...SnapshotLabels.method, ...SnapshotLabels.application, ...SnapshotLabels.price]) l.key,
    };
    for (final key in ['smpIndex', 'targetPh', 'organicMatterPercent', 'targetBaseSaturation', 'remainingPhosphorus', 'clayPercent', 'clayContent', 'crop', 'cropCycleType', 'maxAluminumSaturation', 'requiredCalciumMagnesium', 'subsurfaceAluminumSaturation', 'subsurfaceCalcium', 'limestonePrnt', 'areaHectares', 'incorporationDepthCm', 'coveredSurfacePercent', 'pricePerTon', 'freightPerTon']) {
      expect(known, contains(key));
    }
  });
}
