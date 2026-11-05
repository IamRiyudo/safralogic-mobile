import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/farms/farm_models.dart';
import 'package:safralogic_mobile/features/map/device_location.dart';
import 'package:safralogic_mobile/features/map/farm_location_page.dart';

import 'support/register_local.dart';

class _FakeLocation implements DeviceLocation {
  _FakeLocation(this.results);
  final List<LocationResult> results;
  int calls = 0;
  final opened = <LocationProblem>[];
  Completer<LocationResult>? hold;

  @override
  Future<LocationResult> locate() {
    calls++;
    if (hold != null) return hold!.future;
    return Future.value(results[(calls - 1).clamp(0, results.length - 1)]);
  }

  @override
  Future<void> openSettings(LocationProblem problem) async => opened.add(problem);
}

void main() {
  final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));

  Future<_FakeLocation> open(WidgetTester tester, List<LocationResult> results) async {
    final fake = _FakeLocation(results);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(FarmLocationPage(farm: farm, location: fake)));
    return fake;
  }

  testWidgets('posição obtida preenche latitude e longitude', (tester) async {
    await open(tester, [const LocationFound(-17.8, -50.9)]);
    await tester.tap(find.text('Usar minha localização'));
    await tester.pumpAndSettle();
    expect(find.text('-17,800000'), findsOneWidget);
    expect(find.text('-50,900000'), findsOneWidget);
  });

  testWidgets('toque duplo durante a busca pede o GPS uma vez só', (tester) async {
    final fake = await open(tester, [const LocationFound(-17.8, -50.9)]);
    fake.hold = Completer();
    await tester.tap(find.text('Usar minha localização'));
    await tester.pump();
    expect(find.text('Buscando sua posição...'), findsOneWidget);
    await tester.tap(find.text('Buscando sua posição...'), warnIfMissed: false);
    await tester.pump();
    expect(fake.calls, 1);
    fake.hold!.complete(const LocationFound(1, 2));
    await tester.pumpAndSettle();
    expect(find.text('Usar minha localização'), findsOneWidget);
  });

  final cases = <LocationProblem, ({String message, String? action})>{
    LocationProblem.permissionDenied: (
      message: 'O app não tem permissão para ver sua posição. Toque em "Tentar de novo" e permita, ou digite a latitude e a longitude.',
      action: 'Tentar de novo',
    ),
    LocationProblem.permissionDeniedForever: (
      message: 'A permissão de localização foi bloqueada. Libere nos ajustes do aparelho, ou digite a latitude e a longitude.',
      action: 'Abrir ajustes do app',
    ),
    LocationProblem.serviceOff: (
      message: 'O GPS do aparelho está desligado. Ligue a localização, ou digite a latitude e a longitude.',
      action: 'Ligar a localização',
    ),
    LocationProblem.timeout: (
      message: 'Não deu para achar sua posição a tempo. Vá para um lugar aberto e tente de novo, ou digite a latitude e a longitude.',
      action: 'Tentar de novo',
    ),
    LocationProblem.failed: (
      message: 'Não foi possível obter sua posição. Tente de novo, ou digite a latitude e a longitude.',
      action: 'Tentar de novo',
    ),
  };

  for (final entry in cases.entries) {
    testWidgets('problema ${entry.key.name}: texto e próxima ação, campos intactos', (tester) async {
      final fake = await open(tester, [LocationFailure(entry.key), const LocationFound(-10, -20)]);
      await tester.tap(find.text('Usar minha localização'));
      await tester.pumpAndSettle();
      expect(find.text(entry.value.message), findsOneWidget);
      expect(find.text(entry.value.action!), findsOneWidget);
      expect(find.text('Faltam 2 itens para salvar a localização: a latitude e a longitude.'), findsOneWidget);

      await tester.tap(find.text(entry.value.action!));
      await tester.pumpAndSettle();
      final retry = entry.value.action == 'Tentar de novo';
      if (retry) {
        expect(fake.calls, 2);
        expect(find.text('-10,000000'), findsOneWidget);
        expect(find.text(entry.value.message), findsNothing);
      } else {
        expect(fake.opened, [entry.key]);
      }
    });
  }
}
