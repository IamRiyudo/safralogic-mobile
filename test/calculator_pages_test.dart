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
import 'package:safralogic_mobile/features/calculator/calculator_history_page.dart';
import 'package:safralogic_mobile/features/calculator/calculator_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'support/fake_backend.dart';

class _FakeAgenda extends AgendaController {
  _FakeAgenda(super.repository);

  @override
  Field? field(int id) => const Field(
        id: 1,
        farmId: 1,
        identification: 'Talhão 7 da encosta norte com nome muito comprido para testar quebra de linha',
        area: 12.5,
        currentCrop: 'Soja',
      );

  @override
  Farm? farm(int id) => const Farm(id: 1, name: 'Fazenda Santa Maria do Rio Verde de Cima', state: 'GO');
}

Future<FakeBackend> _pump(
  WidgetTester tester,
  Widget page, {
  required FakeHandler handler,
  double width = 390,
}) async {
  // Altura grande: a lista é preguiçosa e só monta o que cabe na tela.
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend(handler);
  final service = buildAuthService(backend);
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
      child: MaterialApp(theme: AppTheme.light(), home: page),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  return backend;
}

const _limingResult = {
  'currentBaseSaturation': '40.0',
  'targetBaseSaturation': '60.0',
  'totalCec': '10.00',
  'correctionFactor': '1.18',
  'referenceDosePerHectareTons': '2.35',
  'dosePerHectareTons': '3.53',
  'totalTons': '44.13',
  'regionWarning': 'Método do Cerrado.',
  'steps': [
    {'label': 'Saturação atual', 'formula': 'V1 = SB / T', 'substitution': '4,0 / 10,0', 'result': '40,0', 'unit': '%'},
  ],
  'method': {'code': 'LIMING_BASE_SATURATION', 'name': 'Calagem pela saturação por bases', 'formula': 'NC', 'source': 'Embrapa'},
};

FakeReply _handle(RecordedRequest r) {
  switch ((r.method, r.path)) {
    case ('GET', '/agro-calculations/regions/GO'):
      return FakeReply(200, {
        'region': 'CERRADO',
        'limingMethod': 'LIMING_BASE_SATURATION',
        'acceptedLimingMethods': ['LIMING_BASE_SATURATION'],
      });
    case ('GET', '/agro-calculations/crop-defaults'):
      return FakeReply(200, {
        'cropLabel': 'Soja',
        'liming': {'targetBaseSaturation': 60, 'source': 'Embrapa Cerrados (2004)'},
      });
    case ('POST', '/agro-calculations/liming'):
      return FakeReply(200, _limingResult);
    case ('POST', '/fields/1/agro-calculations/liming'):
      return FakeReply(201, {
        'id': 9,
        'method': 'LIMING_BASE_SATURATION',
        'result': _limingResult,
        'createdAt': '2026-11-05T14:32:00',
      });
    default:
      return FakeReply(404, {});
  }
}

Finder _input(String key) =>
    find.descendant(of: find.byKey(Key('field-$key')), matching: find.byType(TextField));

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_input(key), text);
  await tester.pump();
}

void main() {
  for (final width in [320.0, 390.0, 1024.0]) {
    testWidgets('calculadora abre no método da região, com a V2 da cultura, em ${width.toInt()} px', (tester) async {
      await _pump(tester, const CalculatorPage(fieldId: 1), handler: _handle, width: width);

      expect(tester.takeException(), isNull);
      expect(find.text('Calagem V%, Saturação por bases'), findsOneWidget);
      // V2 vem do manual da região para a cultura; PRNT nunca vem preenchido.
      expect(tester.widget<TextField>(_input('targetBaseSaturation')).controller!.text, '60');
      expect(tester.widget<TextField>(_input('limestonePrnt')).controller!.text, '');
      expect(tester.widget<TextField>(_input('areaHectares')).controller!.text, '12,5');
      expect(find.textContaining('Alvo da calagem preenchido pela cultura Soja'), findsOneWidget);
      expect(find.text('Falta informar: cálcio (Ca), magnésio (Mg), potássio (K), acidez potencial (H+Al), PRNT do calcário'),
          findsOneWidget);
      expect(find.text('Salvar'), findsOneWidget);
    });
  }

  testWidgets('digitar os teores calcula no backend, mostra o resultado e salva no histórico', (tester) async {
    final backend = await _pump(tester, const CalculatorPage(fieldId: 1), handler: _handle);

    await _type(tester, 'calcium', '2,5');
    await _type(tester, 'magnesium', '1,2');
    await _type(tester, 'potassium', '0,30');
    await _type(tester, 'potentialAcidity', '6,0');
    await _type(tester, 'limestonePrnt', '85');
    // Antes do tempo sem digitar não há chamada: o cálculo não vai a cada tecla.
    expect(backend.requests.where((r) => r.path == '/agro-calculations/liming'), isEmpty);
    await tester.pump(calculatorDebounce + const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    final calls = backend.requests.where((r) => r.path == '/agro-calculations/liming').toList();
    expect(calls, hasLength(1));
    expect(calls.single.body, {
      'sample': {
        'calcium': 2.5,
        'magnesium': 1.2,
        'potassium': 0.3,
        'sodium': null,
        'aluminum': null,
        'potentialAcidity': 6.0,
        'unit': 'CMOLC_DM3',
      },
      'targetBaseSaturation': 60.0,
      'limestonePrnt': 85.0,
      'areaHectares': 12.5,
      'application': {'incorporationDepthCm': 20.0, 'coveredSurfacePercent': 100.0},
      'stateUf': 'GO',
    });
    expect(find.text('3,53 t/ha'), findsWidgets);
    expect(find.text('Método do Cerrado.'), findsOneWidget);

    await tester.tap(find.text('Salvar'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    final saves = backend.requests.where((r) => r.path == '/fields/1/agro-calculations/liming').toList();
    expect(saves, hasLength(1));
    // O app manda só a entrada; o backend recalcula e grava.
    expect((saves.single.body as Map).containsKey('dosePerHectareTons'), isFalse);
    expect(find.text('Salvo'), findsOneWidget);
    expect(find.textContaining('Este cálculo está no histórico'), findsOneWidget);

    // Mudar um valor reabilita o botão para salvar outro cenário.
    await _type(tester, 'limestonePrnt', '90');
    expect(find.text('Salvar'), findsOneWidget);
  });

  testWidgets('valor fora do limite mostra o erro inline depois de sair do campo e não chama o backend', (tester) async {
    final backend = await _pump(tester, const CalculatorPage(fieldId: 1), handler: _handle);

    await _type(tester, 'calcium', '2,5');
    await _type(tester, 'magnesium', '1,2');
    await _type(tester, 'potassium', '0,30');
    await _type(tester, 'potentialAcidity', '6,0');
    await _type(tester, 'limestonePrnt', '0');
    await tester.tap(_input('areaHectares'));
    await tester.pump();

    expect(find.text('O PRNT deve ser maior que zero'), findsOneWidget);
    expect(find.text('Corrija: PRNT do calcário'), findsOneWidget);
    await tester.pump(calculatorDebounce + const Duration(milliseconds: 100));
    expect(backend.requests.where((r) => r.path == '/agro-calculations/liming'), isEmpty);
  });

  testWidgets('erro do backend no cálculo aparece com a mensagem dele', (tester) async {
    await _pump(
      tester,
      const CalculatorPage(fieldId: 1),
      handler: (r) => r.path == '/agro-calculations/liming'
          ? FakeReply(422, {'message': 'Valor fora da faixa do manual.'})
          : _handle(r),
    );
    await _type(tester, 'calcium', '2,5');
    await _type(tester, 'magnesium', '1,2');
    await _type(tester, 'potassium', '0,30');
    await _type(tester, 'potentialAcidity', '6,0');
    await _type(tester, 'limestonePrnt', '85');
    await tester.pump(calculatorDebounce + const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Valor fora da faixa do manual.'), findsOneWidget);
    expect(find.text('Salvar'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  group('histórico', () {
    Map<String, dynamic> item(int id, String method, Map<String, dynamic> result) => {
          'id': id,
          'method': method,
          'result': result,
          'createdAt': '2026-11-05T14:32:00',
        };

    FakeReply history(RecordedRequest r) {
      return FakeReply(200, {
        'content': [
          item(2, 'GYPSUM_CLAY_CONTENT', {'dosePerHectareKg': '1750'}),
          item(1, 'LIMING_SMP_INDEX', {'dosePerHectareTons': 1.1}),
        ],
        'page': {'size': 20, 'number': 0, 'totalElements': 45, 'totalPages': 3},
      });
    }

    testWidgets('lista paginada no formato do backend, com total escrito e carregar mais', (tester) async {
      final backend = await _pump(
        tester,
        const CalculatorHistoryPage(fieldId: 1),
        handler: (r) => r.path == '/fields/1/agro-calculations' ? history(r) : FakeReply(404, {}),
      );

      expect(find.text('Gessagem (Circular Técnica 32)'), findsOneWidget);
      expect(find.text('1.750 kg/ha de gesso'), findsOneWidget);
      expect(find.text('1,10 t/ha de calcário'), findsOneWidget);
      expect(find.text('Mostrando 2 de 45'), findsOneWidget);
      expect(find.text('Carregar mais'), findsOneWidget);
      expect(backend.requests.first.path, '/fields/1/agro-calculations');
    });

    testWidgets('histórico vazio explica como salvar um cálculo', (tester) async {
      await _pump(
        tester,
        const CalculatorHistoryPage(fieldId: 1),
        handler: (_) => FakeReply(200, {'content': [], 'page': {'number': 0, 'totalElements': 0, 'totalPages': 0}}),
      );
      expect(find.text('Nenhum cálculo salvo'), findsOneWidget);
    });

    testWidgets('excluir pede confirmação, apaga no servidor e recarrega a lista', (tester) async {
      final backend = await _pump(
        tester,
        const CalculatorHistoryPage(fieldId: 1),
        handler: (r) => r.method == 'DELETE' ? FakeReply(204) : history(r),
      );

      await tester.tap(find.byTooltip('Excluir cálculo de Gessagem (Circular Técnica 32)'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir cálculo do histórico'), findsOneWidget);
      await tester.tap(find.text('Excluir cálculo'));
      await tester.pumpAndSettle();

      expect(backend.requests.where((r) => r.method == 'DELETE').single.path, '/agro-calculations/2');
      expect(backend.requests.where((r) => r.method == 'GET'), hasLength(2));
    });

    testWidgets('falha ao carregar mostra erro com nova tentativa', (tester) async {
      await _pump(tester, const CalculatorHistoryPage(fieldId: 1), handler: (_) => FakeReply(500, {}));
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });
}
