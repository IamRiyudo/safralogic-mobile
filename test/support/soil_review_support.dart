import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';

import 'fake_backend.dart';
import 'onda4_support.dart';

/// Camada de 0–20 cm do Cerrado: cálcio impresso em mmolc/dm³, alumínio já
/// corrigido pelo agrônomo, V% que não bate com o impresso.
Map<String, Object?> layerJson({
  int id = 10,
  int rowIndex = 0,
  int? depthFrom = 0,
  int? depthTo = 20,
  String? sampleLabel,
  int? fieldId,
  bool depthFromLink = false,
  String consistency = 'DIVERGENT',
}) =>
    {
      'id': id,
      'rowIndex': rowIndex,
      'sampleLabel': sampleLabel,
      'depthFromCm': depthFrom,
      'depthToCm': depthTo,
      'fieldId': fieldId,
      'depthFromLink': depthFromLink,
      'calcium': 2.5,
      'magnesium': 1.2,
      'potassium': 0.2992,
      'aluminum': 0.4,
      'potentialAcidity': 6.0,
      'clayPercent': 35.0,
      'phWater': 5.4,
      'organicMatter': 28.0,
      'organicMatterUnit': 'G_DM3',
      'phosphorus': 12.0,
      'phosphorusMethod': 'MEHLICH_1',
      'potassiumMethod': 'MEHLICH_1',
      'sulfur': 8.5,
      'pageNumber': 1,
      'sourceRowLabel': '0-20 cm',
      'consistencyStatus': consistency,
      'indexChecks': [
        {'index': 'BASE_SATURATION', 'calculated': 40.0, 'declared': 48.0, 'divergencePct': 20.0, 'status': 'DIVERGENT'},
        {'index': 'SUM_OF_BASES', 'calculated': 4.0, 'declared': 4.0, 'divergencePct': 0.0, 'status': 'OK'},
      ],
      'outOfRangeValues': <Object?>[],
      'editedFields': [
        {'field': 'ALUMINUM', 'originalValue': 0.15, 'originalReadingValue': 4, 'originalReadingUnit': 'CMOLC_DM3'},
      ],
      'readings': [
        {'field': 'CALCIUM', 'value': 25, 'unit': 'MMOLC_DM3'},
        {'field': 'ALUMINUM', 'value': 0.4, 'unit': 'CMOLC_DM3'},
      ],
    };

/// Camada de 20–40 cm com potássio fora da faixa plausível.
Map<String, Object?> deepLayerJson({int id = 11}) => {
      'id': id,
      'rowIndex': 1,
      'depthFromCm': 20,
      'depthToCm': 40,
      'calcium': 1.1,
      'potassium': 117.0,
      'consistencyStatus': 'OUT_OF_RANGE',
      'indexChecks': <Object?>[],
      'outOfRangeValues': [
        {'attribute': 'POTASSIUM', 'value': 117, 'minimum': 0, 'maximum': 3, 'suspectedUnits': ['MG_DM3']},
      ],
      'editedFields': <Object?>[],
      'readings': <Object?>[],
    };

Map<String, Object?> analysisJson({String status = 'EXTRACTED', String? reviewedAt, int fieldId = 3}) => {
      'id': 5,
      'fieldId': fieldId,
      'fileName': 'laudo-lab.pdf',
      'objectKey': 'analises-solo/3/5.pdf',
      'extractionStatus': status,
      'labName': 'Lab Solo Vivo',
      'reviewedAt': reviewedAt,
      'createdAt': '2026-10-20T10:00:00',
    };

Map<String, Object?> interpretationJson() => {
      'region': 'CERRADO',
      'manual': 'Recomendações para o uso de corretivos e fertilizantes no Cerrado',
      'attributes': [
        {
          'attribute': 'CALCIUM',
          'label': 'Cálcio (Ca)',
          'status': 'AVAILABLE',
          'value': 2.5,
          'unitSymbol': 'cmolc/dm³',
          'className': 'Adequado',
          'position': 3,
          'scale': ['Baixo', 'Médio', 'Adequado', 'Alto'],
          'source': 'Tabela 3',
          'assumptions': ['Profundidade de 0 a 20 cm'],
        },
        {
          'attribute': 'SODIUM',
          'label': 'Sódio (Na)',
          'status': 'NOT_AVAILABLE',
          'value': null,
          'scale': <Object?>[],
          'assumptions': <Object?>[],
          'reason': 'sem valor',
        },
      ],
    };

Map<String, Object?> fertilizationJson() => {
      'manual': 'Manual do Cerrado',
      'cropLabel': 'Soja',
      'doses': [
        {'nutrient': 'P2O5', 'nutrientLabel': 'Fósforo (P2O5)', 'stage': 'Semeadura', 'minimum': 80, 'maximum': 80, 'source': 'Tabela 7'},
        {'nutrient': 'K2O', 'nutrientLabel': 'Potássio (K2O)', 'stage': 'Semeadura', 'minimum': 0, 'maximum': 45},
        {'nutrient': 'N', 'nutrientLabel': 'Nitrogênio (N)', 'stage': 'Cobertura', 'reason': 'A soja fixa o nitrogênio.'},
      ],
      'assumptions': ['Produtividade esperada de 3,5 t/ha'],
    };

/// Resposta padrão do backend falso para a revisão; sobrescreva o que o teste muda.
FakeReply reviewReply(SpyRequest r, {List<Map<String, Object?>>? layers, Map<String, Object?>? analysis}) {
  switch ((r.method, r.path)) {
    case ('GET', '/soil-analyses/5'):
      return FakeReply(200, analysis ?? analysisJson());
    case ('GET', '/soil-analyses/5/layers'):
      return FakeReply(200, layers ?? [layerJson(), deepLayerJson()]);
    case ('GET', final p) when p.endsWith('/interpretation'):
      return FakeReply(200, interpretationJson());
    case ('POST', final p) when p.endsWith('/fertilization'):
      return FakeReply(200, fertilizationJson());
    default:
      return FakeReply(404, {});
  }
}

/// Sobe uma tela inteira (com `Scaffold` próprio) alta o bastante para montar tudo.
Future<void> pumpScreen(WidgetTester tester, Widget page, {double width = 390, double height = 5000}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: page));
  await tester.pump();
}
