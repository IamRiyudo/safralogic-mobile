import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/calculator/calculator_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/soil/review/calculator_layer_picker.dart';
import 'package:safralogic_mobile/features/soil/review/review_models.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';
import 'support/soil_review_support.dart';

class _FakeAgenda extends AgendaController {
  _FakeAgenda(super.repository);

  @override
  Field? field(int id) => const Field(id: 1, farmId: 1, identification: 'Talhão 7', area: 12.5, currentCrop: 'Soja');

  @override
  Farm? farm(int id) => const Farm(id: 1, name: 'Fazenda Santa Maria', state: 'GO');
}

const _indicesResult = {
  'sumOfBases': {'value': '4.00', 'interpretation': 'ADEQUATE', 'adequateLowerBound': '3', 'adequateUpperBound': '6'},
  'method': {'name': 'Índices do solo', 'formula': 'SB', 'source': 'Embrapa'},
  'steps': <Object?>[],
};

FakeReply _handle(SpyRequest r, {List<Map<String, Object?>>? layers}) {
  switch ((r.method, r.path)) {
    case ('GET', '/agro-calculations/regions/GO'):
      return FakeReply(200, {
        'region': 'CERRADO',
        'limingMethod': 'SOIL_FERTILITY_INDICES',
        'acceptedLimingMethods': <Object?>[],
      });
    case ('GET', '/agro-calculations/crop-defaults'):
      return FakeReply(200, {'cropLabel': 'Soja'});
    case ('GET', '/fields/1/soil-analyses'):
      return FakeReply(200, {
        'content': [analysisJson(fieldId: 1)],
        'page': {'number': 0, 'size': 100, 'totalElements': 1, 'totalPages': 1},
      });
    case ('GET', '/soil-analyses/5/layers'):
      return FakeReply(200, layers ?? [layerJson(consistency: 'OK'), deepLayerJson()]);
    case ('POST', '/agro-calculations/soil-fertility-indices'):
      return FakeReply(200, _indicesResult);
    case ('POST', '/fields/1/agro-calculations/soil-fertility-indices'):
      return FakeReply(201, {'id': 9, 'method': 'SOIL_FERTILITY_INDICES', 'result': _indicesResult, 'createdAt': '2026-11-05T14:32:00'});
    default:
      return FakeReply(404, {});
  }
}

Future<SpyBackend> _pump(WidgetTester tester, SpyHandler handler) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final backend = SpyBackend(handler);
  final service = buildAuthService(FakeBackend((_) => FakeReply(200, {})));
  await service.storage.save(accessToken: sampleAccessToken);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired)..dio.httpClientAdapter = backend;
  final visits = VisitQueue(dio: Dio());
  addTearDown(visits.dispose);
  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: _FakeAgenda(AgendaRepository(dio: api.dio)),
      visits: visits,
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: const CalculatorPage(fieldId: 1)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  return backend;
}

String _typed(WidgetTester tester, String key) => tester
    .widget<TextField>(find.descendant(of: find.byKey(Key('field-$key')), matching: find.byType(TextField)))
    .controller!
    .text;

void main() {
  test('os teores da camada viram a digitação da calculadora, sem converter nada', () {
    final values = calculatorValuesFromLayer(SoilLayer.fromJson(layerJson()));
    expect(values['unit'], 'CMOLC_DM3');
    expect(values['calcium'], '2,5');
    expect(values['potassium'], '0,2992');
    expect(values['potentialAcidity'], '6');
    expect(values['clayContent'], '35');
    expect(values['limingClayContent'], '35');
    expect(values['clayUnit'], 'PERCENT');
    // Campo ausente no laudo fica em branco, nunca zero.
    expect(values['sodium'], '');
    expect(values['smpIndex'], '');
  });

  test('avisos: valor fora da faixa primeiro e depois o índice que não bate', () {
    final warnings = layerWarnings(SoilLayer.fromJson({...deepLayerJson(), 'indexChecks': layerJson()['indexChecks']}));
    expect(warnings.first, startsWith('potássio (K) lido como 117'));
    expect(warnings.last, 'O índice saturação por bases (V%) recalculado é 40%, e o laudo imprime 48%. Releia as bases e o H+Al.');
  });

  testWidgets('sem laudo lido o seletor não aparece e a calculadora segue como era', (tester) async {
    await _pump(tester, (r) => r.path == '/fields/1/soil-analyses' ? FakeReply(200, {'content': <Object?>[]}) : _handle(r));
    expect(find.text('Preencher a partir de um laudo'), findsNothing);
    expect(find.text('Teores do laudo'), findsOneWidget);
  });

  testWidgets('escolher o laudo e a camada preenche os teores e o salvar leva a origem do laudo', (tester) async {
    final backend = await _pump(tester, _handle);
    expect(find.text('Preencher a partir de um laudo'), findsOneWidget);

    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('laudo-lab.pdf, Lab Solo Vivo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer-picker-layer')), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer-picker-layer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0–20 cm').last);
    await tester.pumpAndSettle();

    expect(_typed(tester, 'calcium'), '2,5');
    expect(_typed(tester, 'potassium'), '0,2992');
    expect(find.textContaining('Campos preenchidos a partir de laudo-lab.pdf, 0–20 cm'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    final save = backend.where('POST', '/fields/1/agro-calculations/soil-fertility-indices').single;
    expect(save.query, {'soilAnalysisLayerId': 10});
  });

  testWidgets('voltar a digitar à mão tira a origem do laudo do salvar', (tester) async {
    final backend = await _pump(tester, (r) => _handle(r, layers: [layerJson(consistency: 'OK')]));
    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('laudo-lab.pdf, Lab Solo Vivo'));
    await tester.pumpAndSettle();
    expect(_typed(tester, 'calcium'), '2,5');

    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Digitar os teores manualmente'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    final save = backend.where('POST', '/fields/1/agro-calculations/soil-fertility-indices').single;
    expect(save.query, isEmpty);
  });

  testWidgets('laudo por amostra só oferece as ligadas a este talhão', (tester) async {
    await _pump(
      tester,
      (r) => _handle(r, layers: [
        layerJson(depthFrom: null, depthTo: null, sampleLabel: 'A-1', fieldId: 1),
        layerJson(id: 12, rowIndex: 1, depthFrom: null, depthTo: null, sampleLabel: 'B-2', fieldId: 2),
      ]),
    );
    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('laudo-lab.pdf, Lab Solo Vivo'));
    await tester.pumpAndSettle();
    // Só uma amostra é deste talhão: já vem aplicada, sem pedir para escolher.
    expect(find.byKey(const Key('layer-picker-layer')), findsNothing);
    expect(find.textContaining('Campos preenchidos a partir de laudo-lab.pdf, A-1'), findsOneWidget);
  });
}
