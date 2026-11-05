import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/pending_visit.dart';
import 'package:safralogic_mobile/features/visit/visit_form_page.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

class _FakeAuth extends Fake implements AuthController {}

class _FakeApi extends Fake implements ApiClient {}

class _FakeSettings extends Fake implements AppSettings {}

class _FakeAgenda extends Fake implements AgendaController {
  _FakeAgenda(this._snapshot);
  final AgendaSnapshot? _snapshot;
  @override
  AgendaSnapshot? get snapshot => _snapshot;
}

class _FakeQueue extends Fake implements VisitQueue {
  final List<String> titles = [];
  final List<String> discarded = [];
  final List<String> retried = [];
  @override
  Future<String> add({
    required int fieldId,
    required String title,
    required DateTime date,
    String? diagnostico,
    String? atividades,
    String? proximasEtapas,
    List<String> photoPaths = const [],
    List<DiagnosticItem> diagnosticItems = const [],
    bool announceWhenSent = true,
  }) async {
    titles.add(title);
    return 'local-1';
  }

  @override
  bool isPending(String localId) => false;
  @override
  bool get syncing => false;
  @override
  Future<void> discard(String localId) async => discarded.add(localId);
  @override
  Future<void> retry(String localId) async => retried.add(localId);
}

void main() {
  final longName =
      'Mancha-alvo causada por Corynespora cassiicola em estágio avançado ' * 2;
  final library = [
    LibraryItem(id: 1, name: longName, type: 'DISEASE'),
    const LibraryItem(id: 2, name: 'Lagarta-do-cartucho', type: 'PEST'),
    const LibraryItem(id: 3, name: 'Deficiência de boro', type: 'DEFICIENCY'),
  ];
  late _FakeQueue queue;

  Future<void> open(
    WidgetTester tester, {
    double width = 390,
    double height = 800,
    Widget? home,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    queue = _FakeQueue();
    await tester.pumpWidget(
      AppScope(
        auth: _FakeAuth(),
        api: _FakeApi(),
        agenda: _FakeAgenda(
          AgendaSnapshot(
            syncedAt: DateTime(2026, 11, 5),
            farms: const [],
            fields: const [],
            operations: const [],
            visits: const [],
            library: library,
          ),
        ),
        visits: queue,
        settings: _FakeSettings(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home:
              home ??
              const VisitFormPage(
                fieldId: 3,
                fieldName: 'Talhão 7 da Fazenda Santa Esperança do Cerrado',
              ),
        ),
      ),
    );
  }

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
    expect(queue.titles, isEmpty);
  });

  testWidgets('rolar até o fim não deixa salvar sem título', (tester) async {
    await open(tester, width: 390, height: 520);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar visita'));
    await tester.pumpAndSettle();

    expect(queue.titles, isEmpty);
    expect(
      find.text('Dê um título à visita, como "Vistoria de pragas".'),
      findsOneWidget,
    );
  });

  testWidgets('com título, salva na fila do aparelho', (tester) async {
    await open(tester);
    await tester.enterText(
      find.byType(TextField).first,
      '  Vistoria de pragas ',
    );
    await tester.pump();

    await tester.tap(find.text('Salvar visita'));
    await tester.pumpAndSettle();

    expect(queue.titles, ['Vistoria de pragas']);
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

  testWidgets(
    'item da fila com falha mostra o motivo, tentar de novo e descartar com confirmação',
    (tester) async {
      await open(
        tester,
        width: 320,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PendingVisitTile(
              localId: 'abc',
              title: 'Monitoramento de pragas e doenças no talhão com nome muito comprido para caber',
              subtitle: '05/11/2026, 12 foto(s)',
              status: 'Envio parado',
              error:
                  'O servidor recusou a visita: ${'motivo muito longo ' * 12}',
            ),
          ),
        ),
      );

      expect(find.text('Envio parado'), findsOneWidget);
      await tester.tap(find.text('Tentar de novo'));
      expect(queue.retried, ['abc']);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar esta visita?'), findsOneWidget);
      expect(queue.discarded, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
      await tester.pumpAndSettle();
      expect(queue.discarded, ['abc']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('item da fila sem falha: só o selo de situação, sem ações', (
    tester,
  ) async {
    await open(
      tester,
      home: Scaffold(
        body: PendingVisitTile(
          localId: 'abc',
          title: 'Visita',
          subtitle: 'Talhão 1',
          status: 'Fotos 1/2',
        ),
      ),
    );

    expect(find.text('Fotos 1/2'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
  });

  test('PendingVisit continua expondo statusLabel', () {
    expect(
      PendingVisit(
        localId: 'x',
        fieldId: 1,
        title: 't',
        date: DateTime(2026),
        createdAt: DateTime(2026),
      ).statusLabel,
      'Aguardando envio',
    );
  });
}
