import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/field/field_page.dart';

import 'support/local_support.dart';
import 'support/onda4_support.dart';

AgendaSnapshot get _snap => AgendaSnapshot(
  syncedAt: DateTime(2026, 11, 5),
  farms: const [Farm(id: 1, name: 'Fazenda Boa Vista')],
  fields: const [Field(id: 3, farmId: 1, identification: 'Talhão 1', currentCrop: 'Soja')],
  operations: const [],
  visits: const [],
);

void main() {
  for (final w in [320.0, 390.0, 1024.0]) {
    testWidgets('ficha em $w px tem as quatro abas, sem estourar, e troca entre elas', (tester) async {
      final local = TestLocal();
      addTearDown(local.close);
      await pumpScoped(tester, const FieldPage(fieldId: 3), _snap, width: w, height: 3000, local: local.data);
      for (final label in ['Visitas', 'Operações', 'Safras', 'Laudos']) {
        expect(find.textContaining(label), findsWidgets, reason: label);
      }
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Safras').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Safras'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Laudos'));
      await tester.tap(find.text('Laudos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Enviar laudo'), findsOneWidget);
      expect(find.text('Calculadora do talhão'), findsOneWidget, reason: 'ponto de entrada da calculadora');
      expect(tester.takeException(), isNull);
    });
  }
}
