import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/visit/visit_detail_page.dart';
import 'package:safralogic_mobile/features/visit/visit_draft.dart';
import 'package:safralogic_mobile/features/visit/visit_form_page.dart';

import 'support/fake_backend.dart';
import 'support/visit_support.dart';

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

/// A pilha com a visita 7 no aparelho, como se tivesse descido do servidor.
Future<VisitStack> _stack(WidgetTester tester, Visit visit, {FakeHandler? handler, OfflineCoordinator? coordinator}) async {
  final stack = VisitStack(handler: handler, coordinator: coordinator);
  await tester.runAsync(() async {
    await stack.local.seed('farms', {'id': 1, 'name': 'Fazenda Boa Vista'});
    await stack.local.seed('fields', {'id': 3, 'farmId': 1, 'identification': 'Talhão 1'}, parentEntity: 'farms', parentId: 1);
    await stack.local.seed('visits', visit.toJson(), parentEntity: 'fields', parentId: 3);
  });
  return stack;
}

Future<List<OutboxEntry>> _outbox(WidgetTester tester, VisitStack stack) async => (await tester.runAsync(stack.local.outbox))!;

void main() {
  group('ações na ficha da visita', () {
    Future<VisitStack> pump(WidgetTester tester, Visit visit, {double width = 390, OfflineCoordinator? coordinator, FakeHandler? handler}) async {
      final stack = await _stack(tester, visit, coordinator: coordinator, handler: handler);
      await stack.pump(tester, _Host(builder: (_) => VisitDetailPage(visit: visit)), width: width, coordinator: coordinator);
      await _open(tester);
      return stack;
    }

    testWidgets('visita em aberto oferece finalizar, editar e excluir', (tester) async {
      await pump(tester, _visit());
      expect(find.text('Finalizar visita'), findsOneWidget);
      expect(find.text('Editar visita'), findsOneWidget);
      expect(find.text('Excluir visita'), findsOneWidget);
    });

    testWidgets('visita finalizada só pode ser excluída', (tester) async {
      await pump(tester, _visit(open: false));
      expect(find.text('Finalizar visita'), findsNothing);
      expect(find.text('Editar visita'), findsNothing);
      expect(find.text('Excluir visita'), findsOneWidget);
    });

    testWidgets('finalizar: recusar não grava nada; confirmar grava no aparelho na hora e fecha', (tester) async {
      final stack = await pump(tester, _visit());
      await tester.tap(find.text('Finalizar visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await _outbox(tester, stack), isEmpty);

      await tester.tap(find.text('Finalizar visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finalizar visita').last);
      await tester.pumpAndSettle();

      final entry = (await _outbox(tester, stack)).single;
      expect(entry.kind, 'finalize');
      expect(entry.payloadJson, contains('"path":"/visits/7/finalize"'));
      expect(entry.payloadJson, contains('"finishedAt"'));
      expect(find.text('abrir'), findsOneWidget, reason: 'voltou para a lista');
    });

    testWidgets('excluir: confirmar apaga do aparelho, pede o DELETE e fecha', (tester) async {
      final stack = await pump(tester, _visit());
      await tester.tap(find.text('Excluir visita'));
      await tester.pumpAndSettle();
      expect(find.textContaining('apaga também as fotos'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir visita'));
      await tester.pumpAndSettle();

      final entry = (await _outbox(tester, stack)).single;
      expect(entry.kind, OutboxKinds.delete);
      expect(entry.payloadJson, contains('"path":"/visits/7"'));
      expect(await tester.runAsync(() => stack.local.data.byId('visits', 7)), isNull);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('sem sinal grava do mesmo jeito e avisa que vai subir depois', (tester) async {
      final stack = await pump(tester, _visit(), coordinator: OfflineCoordinator());
      await tester.tap(find.text('Excluir visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir visita'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(await _outbox(tester, stack), hasLength(1));
      expect(find.text('Salvo no aparelho, será enviado quando houver sinal.'), findsOneWidget);
    });

    testWidgets('finalização recusada pelo servidor: a visita mostra o motivo, Tentar de novo e Descartar com confirmação', (tester) async {
      final stack = await pump(tester, _visit(), handler: (_) => FakeReply(409, {'messages': ['Visita já finalizada não pode ser editada']}));
      await tester.tap(find.text('Finalizar visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finalizar visita').last);
      await tester.pumpAndSettle();
      await tester.runAsync(stack.upload); // a recusa chega depois
      await stack.settle(tester);

      await tester.pumpWidget(const SizedBox());
      await stack.pump(tester, VisitDetailPage(visit: _visit()));
      await stack.settle(tester);

      expect(find.text('Finalização aguardando envio'), findsOneWidget);
      expect(find.text('Visita já finalizada não pode ser editada'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar a finalização?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await _outbox(tester, stack), hasLength(1)); // cancelar não descarta

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
      await tester.pumpAndSettle();
      await stack.settle(tester);
      expect(await _outbox(tester, stack), isEmpty);
      expect(find.text('Em aberto'), findsOneWidget); // voltou ao normal
    });

    testWidgets('fotos que ainda não subiram aparecem como aguardando envio', (tester) async {
      final stack = await pump(tester, _visit());
      final dir = await tester.runAsync(stack.accountDir);
      final photo = await tester.runAsync(() async => (await File('${dir!.path}/f.jpg').create())..writeAsBytesSync([1]));
      await tester.runAsync(() => stack.repository().update(
        7,
        title: 'Vistoria de pragas',
        diagnostico: 'Lagarta no V4',
        atividades: 'Caminhada em X',
        proximasEtapas: 'Pulverizar em 5 dias',
        items: const [],
        keptPhotoKeys: const [],
        newPhotoPaths: [photo!.path],
      ));
      await stack.settle(tester);
      await tester.scrollUntilVisible(find.text('1 foto aguardando envio'), 300, scrollable: find.byType(Scrollable).first);

      expect(find.text('1 foto aguardando envio'), findsOneWidget);
    });
  });

  group('edição da visita', () {
    Future<(VisitStack, List<Object?>)> pump(WidgetTester tester, Visit visit, {double width = 390}) async {
      final stack = await _stack(tester, visit);
      final results = <Object?>[];
      await stack.pump(
        tester,
        _Host(
          onResult: results.add,
          builder: (_) => VisitFormPage(
            fieldId: 3,
            fieldName: 'Talhão 1',
            existing: visit,
            drafts: VisitDraftStore(stack.drafts),
          ),
        ),
        width: width,
      );
      await _open(tester);
      return (stack, results);
    }

    testWidgets('abre preenchida, com a data fixa e botão de salvar alterações', (tester) async {
      await pump(tester, _visit());
      expect(find.text('Editar visita'), findsOneWidget);
      expect(find.text('Vistoria de pragas'), findsWidgets);
      expect(find.text('Lagarta no V4'), findsOneWidget);
      expect(find.textContaining('20/10/2026, não muda depois de registrada'), findsOneWidget);
      expect(find.text('Salvar alterações'), findsOneWidget);
    });

    testWidgets('salvar grava o objeto inteiro e as fotos que ficam; remover uma tira a chave', (tester) async {
      final (stack, results) = await pump(tester, _visit(photos: ['a.jpg', 'b.jpg']));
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

      final entry = (await _outbox(tester, stack)).single;
      final request = jsonDecode(entry.payloadJson) as Map<String, dynamic>;
      expect(request['method'], 'PUT');
      expect(request['path'], '/visits/7');
      final body = request['body'] as Map<String, dynamic>;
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

    testWidgets('campo obrigatório vazio bloqueia o salvamento e diz qual é', (tester) async {
      final (stack, results) = await pump(tester, _visit());
      await tester.enterText(_field('Caminhada em X'), '');
      await tester.pump();
      expect(find.text('Falta 1 item para salvar a visita: as atividades.'), findsOneWidget);
      await tester.ensureVisible(find.text('Salvar alterações'));
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(await _outbox(tester, stack), isEmpty);
      expect(find.textContaining('Atividades realizadas é obrigatório'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('sair com alteração pede confirmação', (tester) async {
      await pump(tester, _visit());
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
        await pump(tester, v, width: w);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
