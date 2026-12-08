import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/widgets/form_parts.dart';
import 'package:safralogic_mobile/features/assistant/assistant_page.dart';

import 'support/fake_stream_backend.dart';

/// O cartão de Confirmar e os botões de escolha do chat, na tela, em 320 e 390.
void main() {
  late FakeStreamBackend backend;

  setUp(() => backend = FakeStreamBackend());

  Future<void> pumpPage(WidgetTester tester, {double width = 390}) async {
    await pumpWithStreamBackend(
      tester,
      const AssistantPage(),
      backend,
      width: width,
    );
    await tester.pump(const Duration(milliseconds: 10));
  }

  /// O Dio e o cofre de tokens usam futuros reais: dá tempo real a eles e
  /// depois avança o relógio falso.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Espera uma condição de verdade (nunca um tempo fixo): dá tempo real ao
  /// Dio e repinta até ela ficar verdadeira.
  Future<void> until(WidgetTester tester, bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('condição não ficou verdadeira');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Enviar'));
    await settle(tester);
  }

  Future<void> deliver(WidgetTester tester, Map<String, Object?> event) async {
    backend.sendEvent(event);
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.runAsync(backend.finish);
    await settle(tester);
  }

  Map<String, Object?> pending({
    String type = 'UPDATE',
    List<String> summary = const [
      'Operação: Pulverização do Talhão 01',
      'Situação: Planejada → Concluída',
    ],
    DateTime? expiresAt,
  }) => {
    'event': 'pending_action',
    'id': 'p1',
    'type': type,
    'summary': summary,
    'link': '/operacoes/3',
    'expiresAt': (expiresAt ?? DateTime.now().add(const Duration(minutes: 10)))
        .toUtc()
        .toIso8601String(),
  };

  Future<void> proposeCard(
    WidgetTester tester, {
    Map<String, Object?>? event,
  }) async {
    await ask(tester, 'Conclua a pulverização do Talhão 01');
    await deliver(tester, {'delta': 'Confira antes de salvar.'});
    await deliver(tester, event ?? pending());
    await finish(tester);
  }

  Map<String, Object?> outcome(
    String status, {
    String? undo,
    String? msg,
    String link = '/operacoes/3',
  }) => {
    'status': status,
    'message': msg ?? 'Operação concluída.',
    'link': link,
    'undoActionId': undo,
  };

  for (final width in [320.0, 390.0]) {
    group('largura $width', () {
      testWidgets(
        'o cartão mostra o que muda, com Confirmar e Descartar iguais e de 44 px',
        (tester) async {
          await pumpPage(tester, width: width);
          await proposeCard(tester);

          expect(find.text('Alteração de cadastro'), findsOneWidget);
          expect(find.text('Ainda não foi salvo'), findsOneWidget);
          expect(find.text('Operação'), findsOneWidget);
          expect(find.text('Pulverização do Talhão 01'), findsOneWidget);
          // "antes → depois": o valor antigo riscado e o novo ao lado.
          expect(
            find.textContaining('Planejada', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining('Concluída', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('vale até'), findsOneWidget);

          final confirm = tester.getRect(
            find.widgetWithText(FilledButton, 'Confirmar'),
          );
          final discard = tester.getRect(
            find.widgetWithText(OutlinedButton, 'Descartar'),
          );
          expect(confirm.height, greaterThanOrEqualTo(44));
          expect(discard.height, greaterThanOrEqualTo(44));
          expect(
            confirm.width,
            closeTo(discard.width, 0.5),
            reason: 'antipadrão 27',
          );
          expect(confirm.top, discard.top);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'confirmar trava o cartão, salva e mostra Desfazer; desfazer volta',
        (tester) async {
          await pumpPage(tester, width: width);
          await proposeCard(tester);

          backend.actionGate = Completer<void>();
          backend.actionReplies.add((200, outcome('SAVED', undo: 'u9')));
          await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
          await until(tester, () => backend.actionRequests.isNotEmpty);

          // Enviando: os dois botões travados, um segundo toque não confirma duas vezes.
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Descartar'),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<FilledButton>(find.byType(FilledButton).last)
                .onPressed,
            isNull,
          );
          backend.actionGate!.complete();
          await until(tester, () => find.text('Salvo').evaluate().isNotEmpty);

          expect(backend.actionRequests.length, 1);
          expect(backend.actionRequests.single.path, '/ai/actions/p1/confirm');
          expect(find.text('Operação concluída.'), findsOneWidget);
          expect(find.text('Confirmar'), findsNothing);
          final undo = find.widgetWithText(OutlinedButton, 'Desfazer');
          expect(tester.getSize(undo).height, greaterThanOrEqualTo(44));

          backend.actionReplies.add((
            200,
            outcome('UNDONE', msg: 'Voltou ao que era.'),
          ));
          await tester.tap(undo);
          await until(
            tester,
            () => find.text('Desfeito').evaluate().isNotEmpty,
          );
          expect(backend.actionRequests.last.path, '/ai/actions/u9/undo');
          // O retorno do desfazer fica escrito no cartão, não só o selo.
          expect(find.text('Voltou ao que era.'), findsOneWidget);
          expect(find.text('Desfazer'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'cartão que pede o documento: campo no cartão, Confirmar só com 11 ou 14 dígitos e o número vai no corpo',
        (tester) async {
          await pumpPage(tester, width: width);
          await proposeCard(
            tester,
            event: {
              ...pending(type: 'CREATE', summary: const ['Produtor: Ana Lima']),
              'requiredInput': 'DOCUMENT',
            },
          );

          expect(find.text('CPF ou CNPJ'), findsOneWidget);
          expect(
            find.text('Vai direto ao sistema, sem passar pelo assistente.'),
            findsOneWidget,
          );
          final documentField = find.descendant(
            of: find.byType(AppTextField),
            matching: find.byType(TextField),
          );
          FilledButton confirm() =>
              tester.widget<FilledButton>(find.byType(FilledButton).last);
          expect(confirm().onPressed, isNull, reason: 'sem documento, não confirma');

          await tester.enterText(documentField, '529.982.247');
          await tester.pump();
          expect(confirm().onPressed, isNull, reason: '9 dígitos não bastam');

          // 400: documento recusado; nada gravado e o cartão segue esperando.
          backend.actionReplies.add((
            400,
            {'error': 'Informe um CPF ou CNPJ válido.', 'code': 'INVALID_DOCUMENT'},
          ));
          await tester.enterText(documentField, '529.982.247-26');
          await tester.pump();
          await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
          await until(
            tester,
            () => find.text('Informe um CPF ou CNPJ válido.').evaluate().isNotEmpty,
          );
          expect(find.text('Ainda não foi salvo'), findsOneWidget);
          expect(backend.actionRequests.single.data, {'document': '529.982.247-26'});

          backend.actionReplies.add((200, outcome('SAVED', msg: 'Produtor cadastrado.')));
          await tester.enterText(documentField, '529.982.247-25');
          await tester.pump();
          final retry = find.widgetWithText(FilledButton, 'Tentar de novo');
          await tester.ensureVisible(retry);
          await tester.pump();
          await tester.tap(retry);
          await until(tester, () => find.text('Salvo').evaluate().isNotEmpty);
          expect(backend.actionRequests.last.data, {'document': '529.982.247-25'});
          expect(find.text('CPF ou CNPJ'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('cartão sem pedido de documento não mostra o campo nem manda corpo', (tester) async {
        await pumpPage(tester, width: width);
        await proposeCard(tester);
        expect(find.text('CPF ou CNPJ'), findsNothing);
        backend.actionReplies.add((200, outcome('SAVED', undo: 'u1')));
        await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
        await until(tester, () => find.text('Salvo').evaluate().isNotEmpty);
        expect(backend.actionRequests.single.data, isNull);
      });

      testWidgets(
        'salvo com link do talhão: Abrir e Desfazer no mesmo grupo, mesma largura e 44 px',
        (tester) async {
          await pumpPage(tester, width: width);
          await proposeCard(tester);
          backend.actionReplies.add((
            200,
            outcome('SAVED', undo: 'u2', link: '/talhoes/7?aba=operacoes'),
          ));
          await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
          await until(tester, () => find.text('Salvo').evaluate().isNotEmpty);

          final open = find.widgetWithText(FilledButton, 'Abrir');
          final undo = find.widgetWithText(OutlinedButton, 'Desfazer');
          expect(open, findsOneWidget);
          expect(undo, findsOneWidget);
          expect(tester.getSize(open).height, greaterThanOrEqualTo(44));
          expect(tester.getSize(open).width, tester.getSize(undo).width);
          expect(tester.getTopLeft(open).dy, tester.getTopLeft(undo).dy);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('salvo com link sem tela no app: só o Desfazer', (tester) async {
        await pumpPage(tester, width: width);
        await proposeCard(tester);
        backend.actionReplies.add((200, outcome('SAVED', undo: 'u3')));
        await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
        await until(tester, () => find.text('Salvo').evaluate().isNotEmpty);

        expect(find.text('Abrir'), findsNothing);
        expect(find.widgetWithText(OutlinedButton, 'Desfazer'), findsOneWidget);
      });

      testWidgets('descartar diz que nada foi gravado', (tester) async {
        await pumpPage(tester, width: width);
        await proposeCard(tester);
        backend.actionReplies.add((200, outcome('CANCELLED')));
        await tester.tap(find.widgetWithText(OutlinedButton, 'Descartar'));
        await until(
          tester,
          () => find.text('Descartado').evaluate().isNotEmpty,
        );
        expect(backend.actionRequests.single.path, '/ai/actions/p1/cancel');
        expect(find.text('Nada foi gravado.'), findsOneWidget);
        expect(find.text('Confirmar'), findsNothing);
      });

      testWidgets(
        'sem sinal: mensagem clara, sem texto cru, e "Tentar de novo"',
        (tester) async {
          await pumpPage(tester, width: width);
          await proposeCard(tester);
          await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
          await until(
            tester,
            () => find.text('Tentar de novo').evaluate().isNotEmpty,
          );
          expect(
            find.text(
              'Não foi possível falar com o sistema. Verifique sua conexão e tente de novo.',
            ),
            findsOneWidget,
          );
          expect(find.textContaining('Exception'), findsNothing);

          backend.actionReplies.add((200, outcome('SAVED')));
          await tester.ensureVisible(find.text('Tentar de novo'));
          await tester.pump();
          await tester.tap(find.text('Tentar de novo'));
          await until(tester, () => find.text('Salvo').evaluate().isNotEmpty);
          expect(backend.actionRequests.length, 2);
        },
      );

      testWidgets(
        'expirado no servidor (404): diz que venceu e não deixa confirmar',
        (tester) async {
          await pumpPage(tester, width: width);
          await proposeCard(tester);
          backend.actionReplies.add((
            404,
            {'message': 'PendingActionNotFoundException'},
          ));
          await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
          await until(tester, () => find.text('Venceu').evaluate().isNotEmpty);
          expect(
            find.text(
              'Este pedido venceu ou já foi usado. Peça de novo ao assistente.',
            ),
            findsOneWidget,
          );
          expect(find.text('Confirmar'), findsNothing);
          expect(find.textContaining('PendingAction'), findsNothing);
        },
      );

      testWidgets('o prazo passa na tela: o cartão vence sozinho', (
        tester,
      ) async {
        await pumpPage(tester, width: width);
        await proposeCard(
          tester,
          event: pending(
            expiresAt: DateTime.now().add(const Duration(seconds: 2)),
          ),
        );
        expect(find.text('Confirmar'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(find.text('Venceu'), findsOneWidget);
        expect(find.text('Confirmar'), findsNothing);
        expect(backend.actionRequests, isEmpty);
      });

      testWidgets('o leitor de tela recebe o título, o resumo e o estado', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpPage(tester, width: width);
        await proposeCard(tester);
        expect(
          find.bySemanticsLabel(RegExp('Alteração de cadastro')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Situação: de Planejada para Concluída'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Confirmar'), findsOneWidget);
        expect(find.bySemanticsLabel('Descartar'), findsOneWidget);
        handle.dispose();
      });

      testWidgets(
        'botões de escolha: largura igual, alvo de 44 px e o toque envia o valor inteiro',
        (tester) async {
          await pumpPage(tester, width: width);
          await ask(tester, 'Conclua a pulverização do Talhão');
          await deliver(tester, {'delta': 'Qual talhão?'});
          await deliver(tester, {
            'event': 'choices',
            'items': [
              {
                'label': 'Talhão 01',
                'value': 'Conclua a pulverização do Talhão 01',
                'detail': 'Soja, 120,5 ha na Fazenda Boa Vista do Norte',
              },
              {
                'label': 'Talhão 01',
                'value': 'Conclua a pulverização do Talhão 01 da Fazenda Sul',
              },
            ],
          });
          await finish(tester);

          expect(find.text('Qual talhão?'), findsOneWidget);
          expect(find.text('Ou responda com o número.'), findsOneWidget);
          final rows = find.text('Talhão 01');
          expect(rows, findsNWidgets(2));
          final first = tester.getRect(
            find.ancestor(of: rows.first, matching: find.byType(InkWell)).first,
          );
          final second = tester.getRect(
            find.ancestor(of: rows.last, matching: find.byType(InkWell)).first,
          );
          expect(first.width, closeTo(second.width, 0.5));
          expect(first.height, greaterThanOrEqualTo(52));
          expect(second.height, greaterThanOrEqualTo(44));
          expect(tester.takeException(), isNull);

          await tester.tap(rows.first);
          await until(tester, () => backend.requests.length == 2);
          expect(
            backend.requests.last.body['message'],
            'Conclua a pulverização do Talhão 01',
          );
          // Escolhida: as opções travam, não dá para tocar de novo.
          expect(find.text('Ou responda com o número.'), findsNothing);
          await tester.tap(rows.last, warnIfMissed: false);
          await tester.pump();
          expect(backend.requests.length, 2);
          await finish(tester);
        },
      );
    });
  }
}
