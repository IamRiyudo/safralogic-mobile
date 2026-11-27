import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/form_parts.dart';
import 'package:safralogic_mobile/core/widgets/status_badge.dart';
import 'package:safralogic_mobile/features/agenda/models.dart' show Farm;
import 'package:safralogic_mobile/features/stock/stock_item_page.dart';
import 'package:safralogic_mobile/features/stock/stock_page.dart';
import 'package:safralogic_mobile/features/stock/stock_repository.dart';

import 'stock_controller_test.dart' show movement, page;
import 'stock_models_test.dart' show itemJson;
import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;
import 'support/text_fit.dart';

// Medidas do web (Playwright, 390 px, .superpowers/sdd/mobile-estoque/medidas-web.json).
const _farms = [
  Farm(id: 10, name: 'Fazenda Boa Vista', city: 'Uberlândia', state: 'MG'),
];

Future<void> _pump(
  WidgetTester tester,
  Widget Function(StockRepository) home,
) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();
  final backend = FakeBackend((r) {
    if (r.path == '/inventory-items') {
      return FakeReply(
        200,
        page(
          [
            {...itemJson(), 'farmId': 10},
          ],
          elements: 41,
          total: 3,
        ),
      );
    }
    if (r.path == '/inventory-items/7') {
      return FakeReply(200, {...itemJson(), 'farmId': 10});
    }
    return FakeReply(200, page([movement(1)], elements: 1));
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: home(StockRepository(dioFor(backend))),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  testWidgets('lista do estoque em 390 px bate com as medidas do web', (
    tester,
  ) async {
    await _pump(tester, (repo) => StockPage(repository: repo, farms: () => _farms));
    expect(
      tester.getRect(find.byType(AppTextField)).height,
      44,
      reason: 'busca de 44',
    );
    expect(
      tester.getRect(find.byType(FieldBox)).height,
      44,
      reason: 'fazenda de 44',
    );
    final box = tester.getRect(
      find
          .ancestor(
            of: find.text('Só abaixo do mínimo'),
            matching: find.byType(ConstrainedBox),
          )
          .first,
    );
    expect(
      box.height,
      greaterThanOrEqualTo(44),
      reason: 'linha do checkbox de 44',
    );
    expect(
      tester.getRect(find.text('Ureia 45%')).height,
      20,
      reason: 'nome 14/20',
    );
    expect(
      tester.getRect(find.text('Fertilizantes, Fazenda Boa Vista')).height,
      18,
      reason: 'grupo 13/18',
    );
    expect(
      tester.getRect(find.byType(StatusBadge)).height,
      24,
      reason: 'selo de 24',
    );
    expect(
      tester.getRect(find.text('1.250,5 kg')).height,
      20,
      reason: 'saldo 14/20',
    );
    expect(
      tester.getRect(find.text('Mostrando 1–1 de 41')).height,
      18,
      reason: 'total 13/18',
    );
    final name = tester.widget<Text>(find.text('Ureia 45%'));
    expect(name.style?.fontWeight, FontWeight.w500);
    expect(brokenWords(tester), isEmpty);
  });

  testWidgets(
    'ficha do insumo em 390 px: botões de 44 e linhas do extrato com a tipografia do web',
    (tester) async {
      await _pump(
        tester,
        (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
      );
      expect(
        tester
            .getRect(find.widgetWithText(OutlinedButton, 'Ajustar estoque'))
            .height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester
            .getRect(find.widgetWithText(FilledButton, 'Registrar entrada'))
            .height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.getRect(find.text('Entrada').first).height,
        20,
        reason: 'tipo do lançamento 14/20',
      );
      expect(
        tester.getRect(find.text('+10 kg')).height,
        20,
        reason: 'quantidade 14/20',
      );
      expect(
        tester.getRect(find.text('20/11/2026')).height,
        18,
        reason: 'data 13/18',
      );
      final label = tester.getRect(find.text('Preço médio'));
      final value = tester.getRect(find.text('R\$ 3,40 por kg'));
      expect(
        value.left - label.left,
        closeTo(148, 0.5),
        reason: 'rótulo 136 + vão 12, igual ao Dado do web',
      );
    },
  );
}
