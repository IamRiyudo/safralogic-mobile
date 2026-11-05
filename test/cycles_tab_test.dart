import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/cycles_repository.dart';
import 'package:safralogic_mobile/features/cycles/cycles_tab.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';

Map<String, Object?> _cycle(int id, String status, {String? end}) => {
  'id': id,
  'fieldId': 3,
  'name': 'Safra Soja ${2020 + id}',
  'culture': 'Soja',
  'startDate': '2025-10-01',
  'endDate': end,
  'status': status,
};

Future<(SpyBackend, int Function())> _pump(
  WidgetTester tester, {
  required List<Map<String, Object?>> Function() cycles,
  String? culture = 'Soja',
  double width = 390,
  FakeReply Function(SpyRequest)? other,
}) async {
  var changed = 0;
  final backend = SpyBackend((r) {
    if (r.method == 'GET' && r.path == '/fields/3/cycles') return FakeReply(200, cycles());
    return other?.call(r) ?? FakeReply(200, {});
  });
  await pumpPage(
    tester,
    CyclesTab(
      fieldId: 3,
      culture: culture,
      repository: CyclesRepository(dioOn(backend)),
      onChanged: () => changed++,
    ),
    width: width,
  );
  await tester.pumpAndSettle();
  return (backend, () => changed);
}

void main() {
  testWidgets('safra ativa vem primeiro, com situação escrita e só a ação de encerrar', (tester) async {
    await _pump(tester, cycles: () => [_cycle(1, 'COMPLETED', end: '2026-03-15'), _cycle(2, 'ACTIVE')]);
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

  testWidgets('iniciar safra pede confirmação, chama a API e atualiza a lista', (tester) async {
    var started = false;
    final (backend, changed) = await _pump(
      tester,
      cycles: () => started ? [_cycle(5, 'ACTIVE')] : [],
      other: (r) {
        if (r.method == 'POST') {
          started = true;
          return FakeReply(201, _cycle(5, 'ACTIVE'));
        }
        return FakeReply(200, {});
      },
    );
    expect(find.text('Nenhuma safra ainda'), findsOneWidget);

    await tester.tap(find.text('Iniciar safra'));
    await tester.pumpAndSettle();
    expect(backend.where('POST', '/fields/3/cycles'), isEmpty, reason: 'só depois do sim');
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar safra').last);
    await tester.pumpAndSettle();

    expect(backend.where('POST', '/fields/3/cycles'), hasLength(1));
    expect(find.text('Em andamento'), findsOneWidget);
    expect(find.text('Encerrar safra'), findsOneWidget);
    expect(changed(), 1);
  });

  testWidgets('recusar a confirmação não chama a API', (tester) async {
    final (backend, changed) = await _pump(tester, cycles: () => []);
    await tester.tap(find.text('Iniciar safra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(backend.where('POST', '/fields/3/cycles'), isEmpty);
    expect(changed(), 0);
  });

  testWidgets('encerrar safra chama o finalize da safra ativa', (tester) async {
    var done = false;
    final (backend, changed) = await _pump(
      tester,
      cycles: () => [done ? _cycle(2, 'COMPLETED', end: '2026-11-05') : _cycle(2, 'ACTIVE')],
      other: (r) {
        if (r.method == 'PUT') {
          done = true;
          return FakeReply(200, _cycle(2, 'COMPLETED', end: '2026-11-05'));
        }
        return FakeReply(200, {});
      },
    );
    await tester.tap(find.text('Encerrar safra'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Encerrar safra').last);
    await tester.pumpAndSettle();
    expect(backend.where('PUT', '/cycles/2/finalize'), hasLength(1));
    expect(find.text('Encerrada'), findsOneWidget);
    expect(find.text('Iniciar safra'), findsOneWidget);
    expect(changed(), 1);
  });

  testWidgets('sem cultura o talhão não inicia safra e o motivo está escrito', (tester) async {
    await _pump(tester, cycles: () => [], culture: null);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Iniciar safra'));
    expect(button.onPressed, isNull);
    expect(find.text('Defina a cultura do talhão antes de iniciar a safra.'), findsOneWidget);
  });

  testWidgets('erro do servidor ao iniciar aparece na tela com a mensagem dele', (tester) async {
    await _pump(
      tester,
      cycles: () => [],
      other: (r) => r.method == 'POST' ? serverError(409, 'Já existe ciclo ativo para este talhão') : FakeReply(200, {}),
    );
    await tester.tap(find.text('Iniciar safra'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar safra').last);
    await tester.pumpAndSettle();
    expect(find.text('Já existe ciclo ativo para este talhão'), findsOneWidget);
  });

  testWidgets('falha ao carregar mostra erro com tentar de novo e recupera', (tester) async {
    var fail = true;
    final backend = SpyBackend((r) => fail ? serverError(500, 'Erro interno') : FakeReply(200, [_cycle(2, 'ACTIVE')]));
    await pumpPage(tester, CyclesTab(fieldId: 3, culture: 'Soja', repository: CyclesRepository(dioOn(backend))));
    await tester.pumpAndSettle();
    expect(find.text('Tentar de novo'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Em andamento'), findsOneWidget);
  });

  for (final w in [320.0, 390.0, 1024.0]) {
    testWidgets('nome longo de safra em $w px não estoura', (tester) async {
      await _pump(
        tester,
        width: w,
        cycles: () => [
          {..._cycle(2, 'ACTIVE'), 'name': 'Safra de Soja Convencional Precoce com Milho Safrinha Consorciado 2025/26 Talhão Várzea Baixa'},
        ],
      );
      expect(tester.takeException(), isNull);
    });
  }
}
