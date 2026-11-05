import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/visit/visit_detail_page.dart';
import 'package:safralogic_mobile/features/visit/visit_form_page.dart';
import 'package:safralogic_mobile/features/visit/visit_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';

Visit _visit({bool open = true, List<String> photos = const []}) => Visit(
  id: 7,
  fieldId: 3,
  title: 'Vistoria de pragas',
  date: DateTime(2026, 10, 20),
  open: open,
  diagnostico: 'Lagarta no V4',
  atividades: 'Caminhada em X',
  proximasEtapas: 'Pulverizar em 5 dias',
  photoKeys: photos,
  diagnosticItems: const [DiagnosticItem(name: 'Lagarta', nivel: 'MODERADO', type: 'PEST')],
);

AgendaSnapshot get _snap => AgendaSnapshot(
  syncedAt: DateTime(2026, 11, 5),
  farms: const [Farm(id: 1, name: 'Fazenda Boa Vista')],
  fields: const [Field(id: 3, farmId: 1, identification: 'Talhão 1')],
  operations: const [],
  visits: const [],
);

Map<String, Object?> _json(Visit v) => v.toJson();

/// Tela com um botão que abre [builder], para a ação poder fechar a página.
class _Host extends StatelessWidget {
  const _Host({required this.builder, this.onResult});

  final WidgetBuilder builder;
  final ValueChanged<Object?>? onResult;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () async {
          final r = await Navigator.of(context).push<Object?>(MaterialPageRoute(builder: builder));
          onResult?.call(r);
        },
        child: const Text('abrir'),
      ),
    ),
  );
}

Finder _field(String text) => find.byWidgetPredicate((w) => w is EditableText && w.controller.text == text);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  group('ações na ficha da visita', () {
    Future<(SpyBackend, int Function())> pump(WidgetTester tester, Visit visit, SpyHandler handler, {double width = 390}) async {
      final backend = SpyBackend(handler);
      final ctx = await pumpScoped(
        tester,
        _Host(builder: (_) => VisitDetailPage(visit: visit, repository: VisitRepository(dioOn(backend)))),
        _snap,
        width: width,
      );
      await _open(tester);
      return (backend, ctx.syncs);
    }

    testWidgets('visita em aberto oferece finalizar, editar e excluir', (tester) async {
      await pump(tester, _visit(), (_) => FakeReply(200, {}));
      expect(find.text('Finalizar visita'), findsOneWidget);
      expect(find.text('Editar visita'), findsOneWidget);
      expect(find.text('Excluir visita'), findsOneWidget);
    });

    testWidgets('visita finalizada só pode ser excluída', (tester) async {
      await pump(tester, _visit(open: false), (_) => FakeReply(200, {}));
      expect(find.text('Finalizar visita'), findsNothing);
      expect(find.text('Editar visita'), findsNothing);
      expect(find.text('Excluir visita'), findsOneWidget);
    });

    testWidgets('finalizar: recusar não chama a API; confirmar chama, atualiza a agenda e fecha', (tester) async {
      final (backend, syncs) = await pump(tester, _visit(), (_) => FakeReply(200, _json(_visit(open: false))));
      final before = syncs();
      await tester.tap(find.text('Finalizar visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(backend.where('PUT', '/visits/7/finalize'), isEmpty);

      await tester.tap(find.text('Finalizar visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finalizar visita').last);
      await tester.pumpAndSettle();
      expect(backend.where('PUT', '/visits/7/finalize'), hasLength(1));
      expect(syncs(), before + 1);
      expect(find.text('abrir'), findsOneWidget, reason: 'voltou para a lista');
    });

    testWidgets('excluir: confirmar chama DELETE e fecha', (tester) async {
      final (backend, _) = await pump(tester, _visit(), (_) => FakeReply(204));
      await tester.tap(find.text('Excluir visita'));
      await tester.pumpAndSettle();
      expect(find.textContaining('apaga também as fotos'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir visita'));
      await tester.pumpAndSettle();
      expect(backend.where('DELETE', '/visits/7'), hasLength(1));
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('erro do servidor fica escrito na tela e a visita continua aberta', (tester) async {
      await pump(tester, _visit(), (r) => serverError(409, 'Visita já finalizada não pode ser editada'));
      await tester.tap(find.text('Finalizar visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finalizar visita').last);
      await tester.pumpAndSettle();
      expect(find.text('Visita já finalizada não pode ser editada'), findsOneWidget);
      expect(find.text('Visita técnica'), findsOneWidget);
    });

    testWidgets('sem sinal diz que falta conexão', (tester) async {
      await pump(tester, _visit(), (_) => throw StateError('offline'));
      await tester.tap(find.text('Excluir visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir visita'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem sinal'), findsOneWidget);
    });
  });

  group('edição da visita', () {
    Future<(SpyBackend, List<Object?>)> pump(WidgetTester tester, Visit visit, SpyHandler handler, {double width = 390}) async {
      final backend = SpyBackend(handler);
      final results = <Object?>[];
      await pumpScoped(
        tester,
        _Host(
          onResult: results.add,
          builder: (_) => VisitFormPage(
            fieldId: 3,
            fieldName: 'Talhão 1',
            existing: visit,
            repository: VisitRepository(dioOn(backend)),
          ),
        ),
        _snap,
        width: width,
      );
      await _open(tester);
      return (backend, results);
    }

    testWidgets('abre preenchida, com a data fixa e botão de salvar alterações', (tester) async {
      await pump(tester, _visit(), (_) => FakeReply(200, {}));
      expect(find.text('Editar visita'), findsOneWidget);
      expect(find.text('Vistoria de pragas'), findsWidgets);
      expect(find.text('Lagarta no V4'), findsOneWidget);
      expect(find.textContaining('20/10/2026, não muda depois de registrada'), findsOneWidget);
      expect(find.text('Salvar alterações'), findsOneWidget);
    });

    testWidgets('salvar manda o objeto inteiro e as fotos que ficam; remover uma tira a chave', (tester) async {
      final (backend, results) = await pump(
        tester,
        _visit(photos: ['a.jpg', 'b.jpg']),
        (_) => FakeReply(200, _json(_visit(photos: ['b.jpg']))),
      );
      await tester.enterText(_field('Vistoria de pragas'), 'Vistoria de pragas V5');
      // Arrastar a tela tira o foco no app; aqui o teclado de teste seguraria a rolagem.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.bySemanticsLabel('Remover foto 1 da visita'), 300, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.bySemanticsLabel('Remover foto 1 da visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Remover foto 1 da visita'));
      await tester.pump();
      await tester.ensureVisible(find.text('Salvar alterações'));
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      final put = backend.where('PUT', '/visits/7').single;
      final body = put.body as Map<String, dynamic>;
      expect(body['title'], 'Vistoria de pragas V5');
      expect(body['diagnostico'], 'Lagarta no V4');
      expect(body['atividades'], 'Caminhada em X');
      expect(body['proximasEtapas'], 'Pulverizar em 5 dias');
      expect(body['fotos'], ['b.jpg']);
      expect(body['diagnosticItems'], [
        {'name': 'Lagarta', 'nivel': 'MODERADO'},
      ]);
      expect(body.containsKey('date'), isFalse, reason: 'a data não muda na edição');
      expect(results, [true]);
    });

    testWidgets('campo obrigatório vazio bloqueia o envio e diz qual é', (tester) async {
      final (backend, results) = await pump(tester, _visit(), (_) => FakeReply(200, {}));
      await tester.enterText(_field('Caminhada em X'), '');
      await tester.pump();
      expect(find.text('Falta 1 item para salvar a visita: as atividades.'), findsOneWidget);
      await tester.ensureVisible(find.text('Salvar alterações'));
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(backend.where('PUT', '/visits/7'), isEmpty);
      expect(find.textContaining('Atividades realizadas é obrigatório'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('erro do servidor fica na tela e a edição continua aberta', (tester) async {
      final (_, results) = await pump(
        tester,
        _visit(),
        (_) => serverError(409, 'Visita já finalizada não pode ser editada'),
      );
      await tester.ensureVisible(find.text('Salvar alterações'));
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(find.text('Visita já finalizada não pode ser editada'), findsOneWidget);
      expect(find.text('Editar visita'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('sair com alteração pede confirmação', (tester) async {
      await pump(tester, _visit(), (_) => FakeReply(200, {}));
      await tester.enterText(_field('Vistoria de pragas'), 'Outro título');
      await tester.pump();
      final state = tester.state<NavigatorState>(find.byType(Navigator).first);
      await state.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Descartar as alterações?'), findsOneWidget);
    });

    for (final w in [320.0, 390.0, 1024.0]) {
      testWidgets('edição em $w px com título enorme não estoura', (tester) async {
        final v = Visit(
          id: 7,
          fieldId: 3,
          title: 'Vistoria de pragas e doenças no talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal',
          date: DateTime(2026, 10, 20),
          open: true,
          diagnostico: 'x',
          atividades: 'y',
          proximasEtapas: 'z',
          photoKeys: const ['a.jpg'],
        );
        await pump(tester, v, (_) => FakeReply(200, {}), width: w);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
