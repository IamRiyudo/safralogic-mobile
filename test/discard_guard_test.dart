import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/library/library_item_page.dart';
import 'package:safralogic_mobile/features/library/library_repository.dart';
import 'package:safralogic_mobile/features/reports/generate_report_page.dart';
import 'package:safralogic_mobile/features/reports/report_models.dart';
import 'package:safralogic_mobile/features/reports/reports_repository.dart';
import 'package:safralogic_mobile/features/reports/send_report_page.dart';

import 'reports_repository_test.dart' show reportJson;
import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/onda7_support.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Abre [page] por cima de uma tela de partida, para o "voltar" ter para onde ir.
Future<void> _openOver(WidgetTester tester, Widget Function() page) async {
  await pumpInScope(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page())),
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await _settle(tester);
}

void main() {
  late QueryBackend backend;
  late TestLocal local;
  setUp(() {
    backend = QueryBackend((_) => FakeReply(404));
    local = TestLocal();
  });
  tearDown(() => local.close());

  Future<void> goBack(WidgetTester tester) async {
    await tester.pump(); // o PopScope só vê o novo estado no quadro seguinte
    await tester.pageBack();
    await _settle(tester);
  }

  group('biblioteca: cadastrar item', () {
    Future<void> open(WidgetTester tester) =>
        _openOver(tester, () => LibraryItemPage(repository: LibraryRepository(local: local.data)));

    testWidgets('sem nada preenchido, voltar sai direto', (tester) async {
      await open(tester);
      await goBack(tester);
      expect(find.text('abrir'), findsOneWidget);
      expect(find.text('Descartar o item?'), findsNothing);
    });

    testWidgets('com o nome digitado, voltar pergunta; "Continuar editando" fica e "Descartar" sai', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'Percevejo');
      await tester.pump();
      await goBack(tester);
      expect(find.text('Descartar o item?'), findsOneWidget);

      await tester.tap(find.text('Continuar editando'));
      await _settle(tester);
      expect(find.text('Cadastrar item'), findsWidgets);
      expect(find.text('abrir'), findsNothing);

      await goBack(tester);
      await tester.tap(find.text('Descartar'));
      await _settle(tester);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('trocar só o tipo também conta como algo preenchido', (tester) async {
      await open(tester);
      await tester.tap(find.text('Doença'));
      await tester.pump();
      await goBack(tester);
      expect(find.text('Descartar o item?'), findsOneWidget);
    });

    testWidgets('editar sem mexer sai direto; mexer no nome pergunta', (tester) async {
      await _openOver(
        tester,
        () => LibraryItemPage(
          repository: LibraryRepository(local: local.data),
          item: const LibraryItem(id: 1, name: 'Ferrugem', type: 'DISEASE'),
        ),
      );
      await goBack(tester);
      expect(find.text('abrir'), findsOneWidget);

      await tester.tap(find.text('abrir'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'Ferrugem asiática');
      await goBack(tester);
      expect(find.text('Descartar as alterações?'), findsOneWidget);
    });
  });

  group('relatório', () {
    testWidgets('gerar: observação digitada pede confirmação ao voltar', (tester) async {
      await _openOver(tester, () => GenerateReportPage(repository: ReportsRepository(local: local.data, dio: dioFor(backend))));
      await goBack(tester);
      expect(find.text('abrir'), findsOneWidget);

      await tester.tap(find.text('abrir'));
      await _settle(tester);
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Cuidado com a ponte');
      await goBack(tester);
      expect(find.text('Descartar o relatório?'), findsOneWidget);
    });

    testWidgets('enviar: mensagem editada pede confirmação ao voltar', (tester) async {
      final report = Report.fromJson(reportJson(7));
      await _openOver(
        tester,
        () => SendReportPage(report: report, repository: ReportsRepository(local: local.data, dio: dioFor(backend)), fieldName: 'Talhão 1'),
      );
      await goBack(tester);
      expect(find.text('abrir'), findsOneWidget);

      await tester.tap(find.text('abrir'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField).last, 'Outro texto');
      await goBack(tester);
      expect(find.text('Descartar a mensagem?'), findsOneWidget);
    });
  });
}
