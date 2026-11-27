import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_card.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_repository.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/text_fit.dart';

String _date(int i) {
  final d = DateTime(2026, 11, 27 + i);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

Map<String, Object?> _day(int i, {bool gap = false}) => {
  'date': _date(i),
  'windSpeedKmh': gap ? null : 10.4 + i,
  'precipitationMm': i == 0 ? 12.5 : 0,
  'precipitationProbabilityPercent': i == 0 ? 80 : 10,
  'humidityPercent': 70 + i,
  'maxTemperatureCelsius': 29.2 + i / 10,
  'minTemperatureCelsius': 18,
};

Map<String, Object?> _body({
  int days = 16,
  String availability = 'AVAILABLE',
  String? reason,
}) => {
  'farmId': 3,
  'availability': availability,
  'fetchedAt': '2026-11-27T09:30:00',
  'reason': reason,
  'days': [for (var i = 0; i < days; i++) _day(i)],
};

Future<void> _io(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<(FakeBackend, List<String>)> _pump(
  WidgetTester tester,
  FakeHandler handler, {
  double width = 390,
  TestLocal? local,
}) async {
  tester.view.physicalSize = Size(width, 4200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();
  final backend = FakeBackend(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://teste'))
    ..httpClientAdapter = backend;
  final store = local ?? TestLocal();
  if (local == null) addTearDown(store.close);
  final opened = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: FarmForecastCard(
            key: UniqueKey(),
            farmId: 3,
            repository: FarmForecastRepository(dio, store.data, clock: () => DateTime(2026, 11, 27, 9, 30)),
            onOpenLink: (url) async => opened.add(url),
          ),
        ),
      ),
    ),
  );
  await _io(tester);
  return (backend, opened);
}

void main() {
  for (final width in [320.0, 390.0]) {
    group('largura ${width.toInt()}', () {
      testWidgets(
        '16 dias, faixa de menos confiável, hora e crédito, sem estouro',
        (tester) async {
          await _pump(tester, (r) => FakeReply(200, _body()), width: width);
          expect(find.text('Previsão do tempo'), findsOneWidget);
          expect(find.text('Atualizado às 09:30'), findsOneWidget);
          expect(find.text('sex., 27/11'), findsOneWidget);
          expect(find.text('12,5 mm, 80%'), findsOneWidget);
          expect(find.text('18 / 29,2 °C'), findsOneWidget);
          expect(find.text('Dias 8 a 16: menos confiável'), findsOneWidget);
          expect(find.text('Chuva'), findsNWidgets(16));
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'sem sinal e sem cópia escreve Sem conexão com Tentar de novo de 44 px',
        (tester) async {
          await _pump(tester, (r) => throw StateError('offline'), width: width);
          expect(find.text('Sem conexão'), findsOneWidget);
          final retry = find.widgetWithText(OutlinedButton, 'Tentar de novo');
          expect(retry, findsOneWidget);
          expect(tester.getSize(retry).height, greaterThanOrEqualTo(44));
          expect(find.text('Dias 8 a 16: menos confiável'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('provedor sem previsão diz o motivo', (tester) async {
        await _pump(
          tester,
          (r) => FakeReply(
            200,
            _body(
              days: 0,
              availability: 'UNAVAILABLE',
              reason: 'O provedor não respondeu.',
            ),
          ),
          width: width,
        );
        expect(find.text('Previsão indisponível'), findsOneWidget);
        expect(find.text('O provedor não respondeu.'), findsOneWidget);
        expect(find.text('Atualizado às 09:30'), findsNothing);
      });

      testWidgets('disponível sem dias diz que não veio nenhum', (
        tester,
      ) async {
        await _pump(
          tester,
          (r) => FakeReply(200, _body(days: 0)),
          width: width,
        );
        expect(
          find.text('Sem dias de previsão para esta fazenda'),
          findsOneWidget,
        );
      });

      testWidgets('erro do servidor escreve a falha e deixa tentar de novo', (
        tester,
      ) async {
        await _pump(
          tester,
          (r) => FakeReply(500, {'message': 'x'}),
          width: width,
        );
        expect(find.text('Não deu para carregar a previsão'), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, 'Tentar de novo'),
          findsOneWidget,
        );
      });

      testWidgets('Tentar de novo busca outra vez e mostra os dias', (
        tester,
      ) async {
        final (backend, _) = await _pump(
          tester,
          (r) => FakeReply(500, {'message': 'x'}),
          width: width,
        );
        backend.handler = (r) => FakeReply(200, _body());
        await tester.tap(find.widgetWithText(OutlinedButton, 'Tentar de novo'));
        await _io(tester);
        expect(find.text('sex., 27/11'), findsOneWidget);
        expect(backend.requests, hasLength(2));
      });

      testWidgets(
        'os dois links do crédito têm 44 px e abrem o endereço certo',
        (tester) async {
          final (_, opened) = await _pump(
            tester,
            (r) => FakeReply(200, _body()),
            width: width,
          );
          final site = find.bySemanticsLabel('Open-Meteo');
          final licence = find.bySemanticsLabel('CC BY 4.0');
          expect(site, findsOneWidget);
          expect(tester.getSize(site).height, greaterThanOrEqualTo(44));
          expect(tester.getSize(licence).height, greaterThanOrEqualTo(44));
          await tester.ensureVisible(site);
          await tester.tap(site);
          await tester.ensureVisible(licence);
          await tester.tap(licence);
          expect(opened, [
            'https://open-meteo.com',
            'https://creativecommons.org/licenses/by/4.0/',
          ]);
        },
      );

      testWidgets('medida ausente vira traço lido como sem dado', (
        tester,
      ) async {
        final body = {
          ..._body(days: 0),
          'days': [_day(0, gap: true)],
        };
        await _pump(tester, (r) => FakeReply(200, body), width: width);
        expect(find.text('—'), findsOneWidget);
        expect(find.bySemanticsLabel('Vento: sem dado'), findsOneWidget);
      });
    });
  }

  testWidgets(
    'sem sinal com cópia guardada mostra a última, avisa que é do aparelho e deixa atualizar',
    (tester) async {
      final local = TestLocal();
      addTearDown(local.close);
      await _pump(tester, (r) => FakeReply(200, _body()), local: local);
      await _pump(tester, (r) => throw StateError('offline'), local: local);
      expect(find.text('sex., 27/11'), findsOneWidget);
      expect(find.text('Atualizado às 09:30'), findsOneWidget);
      expect(
        find.text(
          'Sem conexão. Esta é a última previsão guardada neste aparelho.',
        ),
        findsOneWidget,
      );
      final retry = find.widgetWithText(OutlinedButton, 'Tentar de novo');
      expect(retry, findsOneWidget);
      expect(tester.getSize(retry).height, greaterThanOrEqualTo(44));
    },
  );
}
