import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/visit/visit_draft.dart';
import 'package:safralogic_mobile/features/visit/visit_form_page.dart';

import 'support/visit_support.dart';

void main() {
  final longName =
      'Mancha-alvo causada por Corynespora cassiicola em estágio avançado ' * 2;
  late VisitStack stack;

  Future<void> open(
    WidgetTester tester, {
    double width = 390,
    double height = 800,
    Widget? home,
    Visit? existing,
  }) async {
    stack = VisitStack();
    await tester.runAsync(() async {
      await stack.local.seed('fields', {'id': 3, 'farmId': 1, 'identification': 'Talhão 7'});
      await stack.local.seed('library', {'id': 1, 'name': longName, 'type': 'DISEASE'});
      await stack.local.seed('library', {'id': 2, 'name': 'Lagarta-do-cartucho', 'type': 'PEST'});
      await stack.local.seed('library', {'id': 3, 'name': 'Deficiência de boro', 'type': 'DEFICIENCY'});
    });
    await stack.pump(
      tester,
      home ??
          VisitFormPage(
            fieldId: 3,
            fieldName: 'Talhão 7 da Fazenda Santa Esperança do Cerrado',
            existing: existing,
            drafts: VisitDraftStore(stack.drafts),
          ),
      width: width,
      height: height,
    );
  }

  Future<List<OutboxEntry>> outbox(WidgetTester tester) async =>
      (await tester.runAsync(stack.local.outbox))!;

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'formulário sem estouro em ${width.toInt()} px, com o que falta no rodapé',
      (tester) async {
        await open(tester, width: width);

        expect(find.text('Qual visita'), findsOneWidget);
        expect(
          find.text('Falta 1 item para registrar a visita: o título.'),
          findsOneWidget,
        );
        // O texto de apresentação que ficava no topo saiu.
        expect(find.text('Nova visita'), findsNothing);

        await tester.enterText(
          find.byType(TextField).first,
          'Vistoria de pragas',
        );
        await tester.pump();
        expect(
          find.text('Tudo pronto para registrar a visita.'),
          findsOneWidget,
        );

        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pump();
        expect(find.text('Resumo da visita'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('salvar sem título mostra o erro embaixo do campo e não grava', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.text('Salvar visita'));
    await tester.pump();

    expect(
      find.text('Dê um título à visita, como "Vistoria de pragas".'),
      findsOneWidget,
    );
    expect(await outbox(tester), isEmpty);
  });

  testWidgets('rolar até o fim não deixa salvar sem título', (tester) async {
    await open(tester, width: 390, height: 520);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar visita'));
    await tester.pumpAndSettle();

    expect(await outbox(tester), isEmpty);
    expect(
      find.text('Dê um título à visita, como "Vistoria de pragas".'),
      findsOneWidget,
    );
  });

  testWidgets('com título, grava no aparelho na hora e fecha, sem esperar o servidor', (tester) async {
    await open(tester);
    await tester.enterText(
      find.byType(TextField).first,
      '  Vistoria de pragas ',
    );
    await tester.pump();

    await tester.tap(find.text('Salvar visita'));
    await tester.pumpAndSettle();

    final entries = await outbox(tester);
    expect(entries.single.kind, OutboxKinds.create);
    expect(entries.single.payloadJson, contains('"title":"Vistoria de pragas"'));
    expect(entries.single.payloadJson, contains('"clientRequestId"'));
    expect(entries.single.payloadJson, contains('"startedAt"'));
    expect(find.text('Registrar visita'), findsNothing); // fechou
  });

  testWidgets('o item da biblioteca vai com o id dela no pedido', (tester) async {
    await open(tester, height: 2600);
    await tester.enterText(find.byType(TextField).first, 'Vistoria');
    await tester.ensureVisible(find.text('Buscar praga, doença ou deficiência...'));
    await tester.tap(find.text('Buscar praga, doença ou deficiência...'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagarta-do-cartucho'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salvar visita'));
    await tester.pumpAndSettle();

    expect((await outbox(tester)).single.payloadJson, contains('"libraryItemId":2'));
  });

  testWidgets(
    'item diagnóstico de nome enorme: escolhe a gravidade em um toque, sem estouro',
    (tester) async {
      await open(tester, width: 320, height: 2600);

      await tester.ensureVisible(
        find.text('Buscar praga, doença ou deficiência...'),
      );
      await tester.pump();
      await tester.tap(find.text('Buscar praga, doença ou deficiência...'));
      await tester.pumpAndSettle();
      // A folha agrupa por tipo.
      expect(find.text('Pragas'), findsOneWidget);
      expect(find.text('Doenças'), findsOneWidget);
      await tester.tap(find.text(longName).first);
      await tester.pumpAndSettle();

      final severo = find.text('Severo', skipOffstage: false);
      await tester.ensureVisible(severo);
      await tester.pump();
      expect(find.text('Leve'), findsOneWidget);
      await tester.tap(find.text('Severo'));
      await tester.pump();
      expect(find.text('1 item marcado'), findsOneWidget);
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text('Severo'),
                    matching: find.byType(InkWell),
                  )
                  .first,
            )
            .height,
        greaterThanOrEqualTo(44),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sair com algo preenchido pede confirmação', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'Vistoria');
    await tester.pump();

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Descartar a visita?'), findsOneWidget);

    await tester.tap(find.text('Continuar editando'));
    await tester.pumpAndSettle();
    expect(find.text('Qual visita'), findsOneWidget);
  });

  testWidgets(
    'com o teclado aberto o rodapé continua visível e sem o Cancelar',
    (tester) async {
      await open(tester, height: 600);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();

      final botao = tester.getRect(
        find.widgetWithText(FilledButton, 'Salvar visita'),
      );
      expect(botao.bottom, lessThanOrEqualTo(300));
      expect(find.text('Cancelar'), findsNothing);
      tester.view.resetViewInsets();
    },
  );

  group('visita que espera envio', () {
    Future<void> openTile(WidgetTester tester, {bool stopped = true}) async {
      stack = VisitStack();
      await tester.runAsync(() async {
        await stack.local.seed('fields', {'id': 3, 'farmId': 1, 'identification': 'Talhão 7'});
        await stack.repository().create(
          fieldId: 3,
          title: 'Monitoramento de pragas e doenças no talhão com nome muito comprido para caber',
          date: DateTime(2026, 11, 5),
          clientRequestId: 'k',
        );
        if (stopped) {
          await stack.local.db.update(stack.local.db.outboxEntries).write(
            OutboxEntriesCompanion(
              state: const Value(OutboxStates.blocked),
              lastError: Value('O servidor recusou a visita: ${'motivo muito longo ' * 12}'),
            ),
          );
        }
      });
      await stack.pump(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) => ListenableBuilder(
                listenable: stack.pending,
                builder: (_, _) => stack.pending.all.isEmpty
                    ? const Text('vazio')
                    : PendingVisitTile(item: stack.pending.all.single, subtitle: '05/11/2026, 12 fotos'),
              ),
            ),
          ),
        ),
        width: 320,
      );
    }

    testWidgets('com falha mostra o motivo, tentar de novo e descartar com confirmação', (tester) async {
      await openTile(tester);

      expect(find.text('Envio parado'), findsOneWidget);
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar esta visita?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await outbox(tester), hasLength(1)); // cancelar não descarta

      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect((await outbox(tester)).single.state, OutboxStates.pending);

      expect(tester.takeException(), isNull);
    });

    testWidgets('descartar apaga a visita do aparelho', (tester) async {
      await openTile(tester);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
      await tester.pumpAndSettle();

      expect(await outbox(tester), isEmpty);
      expect(await tester.runAsync(() => stack.local.data.all('visits')), isEmpty);
      await stack.settle(tester);
      expect(find.text('vazio'), findsOneWidget);
    });

    testWidgets('sem falha: só o selo de situação, sem ações', (tester) async {
      await openTile(tester, stopped: false);

      expect(find.text('Aguardando envio'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsNothing);
    });
  });

  group('rascunho', () {
    testWidgets('o texto digitado é guardado logo depois da digitação', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField).first, 'Vistoria de pragas');
      await tester.pump(const Duration(milliseconds: 700));

      expect(stack.drafts.data['rascunho_visita_talhao_3'], isA<Map>());
      expect((stack.drafts.data['rascunho_visita_talhao_3']! as Map)['title'], 'Vistoria de pragas');
    });

    testWidgets('app indo para segundo plano grava na hora, sem esperar a pausa', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField).first, 'Vistoria');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect((stack.drafts.data['rascunho_visita_talhao_3']! as Map)['title'], 'Vistoria');
    });

    testWidgets('o Android mata o app: ao reabrir o formulário o texto volta', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, 'Vistoria de pragas');
      await tester.pump(const Duration(milliseconds: 700));
      final drafts = stack.drafts;

      // O processo morreu: a tela some e uma nova abre sobre o mesmo disco.
      await tester.pumpWidget(const SizedBox());
      await stack.pump(
        tester,
        VisitFormPage(fieldId: 3, fieldName: 'Talhão 7', drafts: VisitDraftStore(drafts)),
      );
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'Vistoria de pragas');
      expect(find.text('Rascunho recuperado'), findsOneWidget);
    });

    testWidgets('salvar apaga o rascunho', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, 'Vistoria');
      await tester.pump(const Duration(milliseconds: 700));
      expect(stack.drafts.data, isNotEmpty);

      await tester.tap(find.text('Salvar visita'));
      await tester.pumpAndSettle();

      expect(stack.drafts.data, isEmpty);
    });

    testWidgets('descartar apaga o rascunho', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, 'Vistoria');
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
      await tester.pumpAndSettle();

      expect(stack.drafts.data, isEmpty);
    });

    testWidgets('desfazer tudo que digitou também apaga o rascunho', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, 'Vistoria');
      await tester.pump(const Duration(milliseconds: 700));
      expect(stack.drafts.data, isNotEmpty);

      await tester.enterText(find.byType(TextField).first, '');
      await tester.pump(const Duration(milliseconds: 700));

      expect(stack.drafts.data, isEmpty);
    });

    testWidgets('o rascunho não leva fotos nem o título de outro talhão', (tester) async {
      await open(tester);
      stack.drafts.data['rascunho_visita_talhao_9'] = {'title': 'De outro talhão'};
      await tester.pumpWidget(const SizedBox());
      await stack.pump(
        tester,
        VisitFormPage(fieldId: 3, fieldName: 'Talhão 7', drafts: VisitDraftStore(stack.drafts)),
      );
      await tester.pumpAndSettle();

      expect(find.text('De outro talhão'), findsNothing);
      expect(find.text('Rascunho recuperado'), findsNothing);
    });
  });
}
