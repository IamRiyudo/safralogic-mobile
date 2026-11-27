import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/zarc/decendium_ruler.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_card.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;
import 'support/text_fit.dart';
import 'zarc_models_test.dart' show window;

// Medidas do web (Playwright, 390 px, .superpowers/sdd/mobile-zarc/medidas-web.json).
Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();
  final backend = FakeBackend((r) => FakeReply(200, window()));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: PlantingWindowCard(
            key: UniqueKey(),
            fieldId: 7,
            repository: PlantingWindowRepository(dioFor(backend)),
            today: DateTime(2026, 11, 27),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  testWidgets('ZARC em 390 px bate com as medidas do web', (tester) async {
    await _pump(tester);

    final box = tester.getRect(find.byType(PlantingWindowCard));
    expect(box.width, 358, reason: 'caixa 358 de largura');

    final title = tester.getRect(find.text('Janela de plantio').first);
    expect(title.height, 24, reason: 'título 15/24');
    expect(title.left - box.left, closeTo(16, 0.5), reason: 'título a 16 da borda (o web tem 17: a Surface do app não soma o filete de 1 px; divergência global registrada)');

    final label = tester.getRect(find.text('Município'));
    final value = tester.getRect(find.text('Uberlândia (MG)'));
    expect(label.height, 24, reason: 'rótulo 13/24');
    expect(value.height, 24, reason: 'valor 15/24');
    expect(value.left - label.left, closeTo(148, 0.5), reason: 'coluna de 136 + vão de 12');

    final ruler = tester.getRect(find.byType(DecendiumRuler));
    expect(ruler.width, closeTo(326, 0.5), reason: 'régua em 326 (web 324: o mesmo filete de 1 px de cada lado que a Surface não desconta)');
    final jan = tester.getRect(find.text('Jan'));
    final fev = tester.getRect(find.text('Fev'));
    expect(jan.height, 18, reason: 'rótulo do mês 13/18');
    expect(fev.left - jan.left, closeTo(155 + 16, 0.5), reason: 'mês 155 (web 154, pelo filete) e vão de 16');

    final cell = tester.getRect(find.byWidgetPredicate((w) => w is Container && w.constraints?.maxHeight == 40).first);
    expect(cell.height, 40, reason: 'célula de 40 de altura');

    final swatch = tester.getRect(find.byWidgetPredicate((w) {
      return w is Container &&
          w.constraints?.maxWidth == 16 &&
          w.constraints?.maxHeight == 16;
    }).first);
    expect(swatch.size, const Size(16, 16), reason: 'amostra da legenda 16x16');
    expect(brokenWords(tester), isEmpty);
  });
}
