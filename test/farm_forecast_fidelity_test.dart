import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_card.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_repository.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/text_fit.dart';

// Medidas do web (Playwright, 390 px, .superpowers/sdd/mobile-clima/medidas-web.json).
// A Surface do app não soma o filete de 1 px da caixa (divergência global registrada):
// recuos e a altura da caixa ficam 1 px (2 px na altura) abaixo do web.
String _date(int i) {
  final d = DateTime(2026, 11, 27 + i);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

Map<String, Object?> _body() => {
  'farmId': 3,
  'availability': 'AVAILABLE',
  'fetchedAt': '2026-11-27T09:30:00',
  'reason': null,
  'days': [
    for (var i = 0; i < 16; i++)
      {
        'date': _date(i),
        'windSpeedKmh': 10.4 + i,
        'precipitationMm': i == 0 ? 12.5 : 0,
        'precipitationProbabilityPercent': i == 0 ? 80 : 10,
        'humidityPercent': 70 + i,
        'maxTemperatureCelsius': 29.2 + i / 10,
        'minTemperatureCelsius': 18,
      },
  ],
};

void main() {
  testWidgets('previsão em 390 px bate com as medidas do web', (tester) async {
    tester.view.physicalSize = const Size(390, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadInter();
    final backend = FakeBackend((r) => FakeReply(200, _body()));
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))
      ..httpClientAdapter = backend;
    final local = TestLocal();
    addTearDown(local.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: FarmForecastCard(
              key: UniqueKey(),
              farmId: 3,
              repository: FarmForecastRepository(dio, local.data),
              onOpenLink: (_) async {},
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }

    final box = tester.getRect(find.byType(FarmForecastCard));
    expect(box.width, 358, reason: 'caixa de 358 (web 358)');
    expect(
      box.height,
      3115,
      reason:
          'altura 3115 (web 3117, menos o filete de 1 px em cima e embaixo)',
    );

    final title = tester.getRect(find.text('Previsão do tempo').first);
    expect(title.height, 24, reason: 'título 15/24');
    expect(
      title.left - box.left,
      closeTo(16, 0.5),
      reason: 'título a 16 (web 17, pelo filete)',
    );

    final updated = tester.getRect(find.text('Atualizado às 09:30'));
    expect(updated.height, 18, reason: 'hora 13/18');
    expect(
      box.right - updated.right,
      closeTo(16, 0.5),
      reason: 'hora a 16 da direita (web 17)',
    );

    final day = tester.getRect(find.text('sex., 27/11'));
    expect(day.height, 24, reason: 'dia 15/24');
    expect(
      day.left - box.left,
      closeTo(16, 0.5),
      reason: 'dia a 16 da borda (web 17)',
    );

    final rain = tester.getRect(find.text('Chuva').first);
    final temp = tester.getRect(find.text('Mín./Máx.').first);
    final wind = tester.getRect(find.text('Vento').first);
    expect(rain.height, 18, reason: 'rótulo 13/18');
    expect(
      temp.top - rain.top,
      closeTo(32, 0.5),
      reason: 'linhas de medida a cada 32 px',
    );
    expect(wind.top - temp.top, closeTo(32, 0.5));
    expect(
      rain.top - day.top,
      closeTo(35, 1),
      reason: 'rótulo da primeira medida a 35 do topo do dia',
    );

    final rainValue = tester.getRect(find.text('12,5 mm, 80%'));
    expect(rainValue.height, 24, reason: 'valor 15/24');
    expect(
      box.right - rainValue.right,
      closeTo(16, 0.5),
      reason: 'valor a 16 da direita (web 17)',
    );

    final nextDay = tester.getRect(find.text('sáb., 28/11'));
    expect(
      nextDay.top - day.top,
      closeTo(185, 0.5),
      reason: 'um dia ocupa 185 px com o filete',
    );

    final band = tester.getRect(find.text('Dias 8 a 16: menos confiável'));
    expect(band.height, 18, reason: 'faixa 13/18');
    final firstLess = tester.getRect(find.text(_labelOf(7)));
    final lastReliable = tester.getRect(find.text(_labelOf(6)));
    expect(
      firstLess.top - lastReliable.top,
      closeTo(184 + 40 + 0, 1),
      reason: 'último dia 184 e faixa de 40, como no web',
    );

    final credit = tester.getRect(find.textContaining('Dados:', findRichText: true));
    expect(
      credit.height,
      greaterThanOrEqualTo(44),
      reason: 'linha do crédito com links de 44 px',
    );
  });
}

String _labelOf(int i) {
  final d = DateTime(2026, 11, 27 + i);
  const w = ['seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.', 'dom.'];
  return '${w[d.weekday - 1]}, ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}
