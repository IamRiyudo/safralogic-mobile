import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/cycles_tab.dart';

import 'support/local_support.dart';
import 'support/onda4_support.dart';
import 'support/register_local.dart';

void main() {
  late TestLocal local;
  late Repos repos;

  setUp(() {
    local = TestLocal();
    repos = Repos(local);
  });
  tearDown(() => local.close());

  Future<int> pump(
    WidgetTester tester, {
    List<Map<String, Object?>> cycles = const [],
    String? culture = 'Soja',
    double width = 390,
  }) async {
    var changed = 0;
    await tester.runAsync(() async {
      await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
      await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
      await seedRow(local, 'fields', fieldJson(3, crop: culture), parentEntity: 'farms', parentId: 1);
      for (final c in cycles) {
        await seedRow(local, 'cycles', c, parentEntity: 'fields', parentId: 3);
      }
    });
    await pumpPage(
      tester,
      CyclesTab(fieldId: 3, culture: culture, repository: repos.cycles, onChanged: () => changed++),
      width: width,
    );
    await tester.pumpAndSettle();
    return changed;
  }

  testWidgets('safra ativa vem primeiro, com situação escrita e só a ação de encerrar', (tester) async {
    await pump(tester, cycles: [cycleJson(1, 'COMPLETED', end: '2026-03-15'), cycleJson(2, 'ACTIVE')]);
    expect(find.text('Em andamento'), findsOneWidget);
    expect(find.text('Encerrada'), findsOneWidget);
    expect(find.text('Desde 01/10/2025'), findsOneWidget);
    expect(find.text('01/10/2025 a 15/03/2026'), findsOneWidget);
    expect(find.text('Encerrar safra'), findsOneWidget);
    expect(find.text('Iniciar safra'), findsNothing);
    final active = tester.getTopLeft(find.text('Safra Soja 2022')).dy;
    final old = tester.getTopLeft(find.text('Safra Soja 2021')).dy;
    expect(active, lessThan(old));
  });

  testWidgets('iniciar safra pede confirmação, grava no aparelho e mostra na hora', (tester) async {
    await pump(tester);
    expect(find.text('Nenhuma safra ainda'), findsOneWidget);

    await tester.tap(find.text('Iniciar safra'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(local.outbox), isEmpty, reason: 'só depois do sim');
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar safra').last);
    await tester.pumpAndSettle();

    final entry = (await tester.runAsync(local.outbox))!.single;
    expect(methodOf(entry), 'POST');
    expect(pathOf(entry), '/fields/3/cycles');
    expect(bodyOf(entry)['startedOn'], '2026-11-05');
    expect(bodyOf(entry)['clientRequestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(find.text('Em andamento'), findsOneWidget);
    expect(find.text('Safra Soja 2026/27'), findsWidgets);
    expect(find.text('Encerrar safra'), findsOneWidget);
  });

  testWidgets('recusar a confirmação não grava nada', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Iniciar safra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(local.outbox), isEmpty);
  });

  testWidgets('encerrar safra grava o finalize da safra ativa e passa para o histórico', (tester) async {
    await pump(tester, cycles: [cycleJson(2, 'ACTIVE')]);
    await tester.tap(find.text('Encerrar safra'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Encerrar safra').last);
    await tester.pumpAndSettle();

    final entry = (await tester.runAsync(local.outbox))!.single;
    expect(methodOf(entry), 'PUT');
    expect(pathOf(entry), '/cycles/2/finalize');
    expect(find.text('Encerrada'), findsOneWidget);
    expect(find.text('Iniciar safra'), findsOneWidget);
  });

  testWidgets('sem cultura o talhão não inicia safra e o motivo está escrito', (tester) async {
    await pump(tester, culture: null);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Iniciar safra'));
    expect(button.onPressed, isNull);
    expect(find.text('Defina a cultura do talhão antes de iniciar a safra.'), findsOneWidget);
  });

  for (final w in [320.0, 390.0, 1024.0]) {
    testWidgets('nome longo de safra em $w px não estoura', (tester) async {
      await pump(
        tester,
        width: w,
        cycles: [
          {...cycleJson(2, 'ACTIVE'), 'name': 'Safra de Soja Convencional Precoce com Milho Safrinha Consorciado 2025/26 Talhão Várzea Baixa'},
        ],
      );
      expect(tester.takeException(), isNull);
    });
  }
}
