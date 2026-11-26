import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/widgets/list_rows.dart';
import 'package:safralogic_mobile/core/widgets/status_badge.dart';
import 'package:safralogic_mobile/features/library/library_item_page.dart';
import 'package:safralogic_mobile/features/library/library_page.dart';

import 'support/biblioteca_support.dart';
import 'support/local_support.dart';

Map<String, dynamic> _item(int id, String name, String type) => {'id': id, 'name': name, 'type': type};

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 400, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(finder);
  await tester.pump();
}

final _items = [
  _item(1, 'Ferrugem asiática', 'DISEASE'),
  _item(2, 'Lagarta-do-cartucho', 'PEST'),
  _item(3, 'Deficiência de boro', 'DEFICIENCY'),
];

/// Texto dentro da lista (o aviso na tela repete o nome do item).
Finder _inList(String text) => find.descendant(of: find.byType(RowList), matching: find.text(text));

Future<TestLocal> _open(
  WidgetTester tester, {
  double width = 390,
  List<Map<String, dynamic>>? items,
  bool offline = false,
}) async {
  final local = TestLocal();
  addTearDown(local.close);
  await tester.runAsync(() async {
    for (final item in items ?? _items) {
      await seedIndexed(local, 'library', item);
    }
  });
  await pumpWithLocal(tester, const LibraryPage(), local, width: width, offline: offline);
  await _settle(tester);
  return local;
}

Future<List<Map<String, dynamic>>> _requests(WidgetTester tester, TestLocal local) async {
  final entries = (await tester.runAsync(local.outbox))!;
  return [for (final e in entries) jsonDecode(e.payloadJson) as Map<String, dynamic>];
}

void main() {
  group('lista', () {
    for (final w in [320.0, 390.0, 1024.0]) {
      testWidgets('mostra os itens com o tipo escrito em $w px', (tester) async {
        await _open(tester, width: w);

        expect(find.text('3 itens no catálogo'), findsNothing); // sem contagem sob o título
        expect(find.text('Ferrugem asiática'), findsOneWidget);
        expect(find.descendant(of: find.byType(StatusBadge), matching: find.text('Doença')), findsOneWidget);
        expect(find.descendant(of: find.byType(StatusBadge), matching: find.text('Praga')), findsOneWidget);
        expect(find.text('Mostrando 1–3 de 3'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('nome de pior caso não estoura em 320 px', (tester) async {
      final longName = 'Podridão-radicular-causada-por-fungos-do-solo-em-lavouras-de-soja-sob-irrigação-por-pivô-central ' * 3;
      await _open(tester, width: 320, items: [_item(1, longName.trim(), 'DISEASE')]);

      expect(tester.takeException(), isNull);
    });

    testWidgets('vazio: explica e oferece cadastrar', (tester) async {
      await _open(tester, items: const []);

      expect(find.text('Nenhum item cadastrado'), findsOneWidget);
      expect(find.text('Cadastrar item'), findsNWidgets(2)); // ferramenta e estado vazio
    });

    testWidgets('filtro de tipo mostra só aquele tipo', (tester) async {
      await _open(tester);

      await tester.tap(find.widgetWithText(TypeChoice, 'Doença'));
      await _settle(tester);

      expect(find.text('1 item encontrado'), findsOneWidget); // contagem junto do filtro
      expect(find.text('Ferrugem asiática'), findsOneWidget);
      expect(find.text('Lagarta-do-cartucho'), findsNothing);
    });

    testWidgets('busca espera a pessoa parar de digitar e acha sem acento', (tester) async {
      await _open(tester);

      await tester.enterText(find.byType(TextField), 'deficiencia');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Ferrugem asiática'), findsOneWidget); // ainda digitando

      await tester.pump(const Duration(milliseconds: 300));
      await _settle(tester);

      expect(find.text('Deficiência de boro'), findsOneWidget);
      expect(find.text('Ferrugem asiática'), findsNothing);
    });

    testWidgets('busca sem resultado: mensagem de filtro, não de catálogo vazio', (tester) async {
      await _open(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 500));
      await _settle(tester);

      expect(find.text('Nenhum item encontrado'), findsOneWidget);
      expect(find.text('Nenhum item com esse filtro'), findsOneWidget); // junto da busca
    });

    testWidgets('histórico longo pagina de 20 em 20', (tester) async {
      await _open(tester, items: [for (var i = 1; i <= 40; i++) _item(i, 'Item ${i.toString().padLeft(2, '0')}', 'PEST')]);

      await _reveal(tester, find.text('Carregar mais'));
      expect(find.text('Mostrando 1–20 de 40'), findsOneWidget);
      await tester.tap(find.text('Carregar mais'));
      await _settle(tester);

      await _reveal(tester, find.textContaining('Mostrando 1–40'));
      expect(find.text('Mostrando 1–40 de 40'), findsOneWidget);
    });
  });

  group('sem sinal', () {
    testWidgets('lê, sem aviso de falta de sinal, e deixa cadastrar', (tester) async {
      await _open(tester, offline: true);

      expect(find.text('Ferrugem asiática'), findsOneWidget);
      expect(find.textContaining('Sem sinal'), findsNothing);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNotNull);
      expect(find.byTooltip('Excluir Ferrugem asiática'), findsOneWidget);
    });

    testWidgets('cadastrar sem sinal: aparece na hora na lista e fica na fila com a chave', (tester) async {
      final local = await _open(tester, offline: true);

      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);
      await tester.tap(find.widgetWithText(TypeChoice, 'Doença'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '  Mosca-branca ');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Item salvo'), findsOneWidget);
      expect(_inList('Mosca-branca'), findsOneWidget);
      expect(find.text('4 itens no catálogo'), findsNothing);
      final request = (await _requests(tester, local)).single;
      expect(request['path'], '/agricultural-libraries');
      final body = request['body'] as Map<String, dynamic>;
      expect(body['name'], 'Mosca-branca');
      expect(body['type'], 'DISEASE');
      expect(body['clientRequestId'], matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    });

    testWidgets('editar o item criado sem sinal, ainda com id negativo, acha o registro', (tester) async {
      final local = await _open(tester, offline: true, items: const []);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item').first);
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'Mosca');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      await tester.pump(const Duration(seconds: 1));
      await tester.tap(_inList('Mosca'));
      await _settle(tester);
      expect(find.text('Editar item'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Mosca-branca');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(_inList('Mosca-branca'), findsOneWidget);
      expect((await _requests(tester, local)), hasLength(1));
      expect(tester.takeException(), isNull);
    });
  });

  group('cadastrar e editar', () {
    testWidgets('nome vazio: erro escrito no campo, nada na fila', (tester) async {
      final local = await _open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);

      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(find.text('Digite o nome da praga, doença ou deficiência.'), findsOneWidget);
      expect(await _requests(tester, local), isEmpty);
    });

    testWidgets('tocar no item abre a edição com os dados e grava o PUT na fila', (tester) async {
      final local = await _open(tester);

      await tester.tap(find.text('Ferrugem asiática'));
      await _settle(tester);
      expect(find.text('Editar item'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Ferrugem asiática'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Ferrugem-asiática');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      final put = (await _requests(tester, local)).single;
      expect(put['method'], 'PUT');
      expect(put['path'], '/agricultural-libraries/1');
      expect(put['body'], {'name': 'Ferrugem-asiática', 'type': 'DISEASE'});
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Item salvo'), findsOneWidget);
      expect(_inList('Ferrugem-asiática'), findsOneWidget);
    });

    testWidgets('nome vazio é recusado mesmo com o campo fora da tela (letra grande, tela baixa)', (tester) async {
      final local = await _open(tester, width: 320);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);
      tester.view.physicalSize = const Size(320, 330);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _settle(tester);

      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(find.text('Digite o nome da praga, doença ou deficiência.'), findsOneWidget);
      expect(await _requests(tester, local), isEmpty);
    });

    testWidgets('formulário cabe em 320 px', (tester) async {
      await _open(tester, width: 320);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);

      expect(find.text('Deficiência'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('excluir', () {
    testWidgets('pede confirmação, e só depois de confirmar tira da lista e grava o DELETE', (tester) async {
      final local = await _open(tester);

      await tester.tap(find.byTooltip('Excluir Ferrugem asiática'));
      await _settle(tester);
      expect(find.text('Excluir item da biblioteca'), findsOneWidget);
      expect(await _requests(tester, local), isEmpty);

      await tester.tap(find.text('Excluir'));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));

      final request = (await _requests(tester, local)).single;
      expect(request['method'], 'DELETE');
      expect(request['path'], '/agricultural-libraries/1');
      expect(find.text('Item excluído'), findsOneWidget);
      expect(_inList('Ferrugem asiática'), findsNothing);
    });

    testWidgets('cancelar não apaga nada', (tester) async {
      final local = await _open(tester);

      await tester.tap(find.byTooltip('Excluir Ferrugem asiática'));
      await _settle(tester);
      await tester.tap(find.text('Cancelar'));
      await _settle(tester);

      expect(await _requests(tester, local), isEmpty);
      expect(find.text('Ferrugem asiática'), findsOneWidget);
    });
  });
}
