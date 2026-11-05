import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/widgets/status_badge.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/library/library_item_page.dart';
import 'package:safralogic_mobile/features/library/library_page.dart';
import 'package:safralogic_mobile/features/library/library_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda7_support.dart';

Map<String, dynamic> _item(int id, String name, String type) => {'id': id, 'name': name, 'type': type};

Map<String, dynamic> _page(List<Map<String, dynamic>> items, {int page = 0, int? total, bool last = true}) => {
      'content': items,
      'number': page,
      'totalElements': total ?? items.length,
      'totalPages': last ? page + 1 : page + 2,
      'last': last,
    };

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

QueryBackend _backend({FakeReply Function(QueryRequest)? other}) => QueryBackend((r) {
      if (r.method == 'GET' && r.path == '/agricultural-libraries') {
        final type = r.query['type'];
        final name = (r.query['name'] as String?)?.toLowerCase() ?? '';
        final filtered = _items
            .where((i) => (type == null || i['type'] == type) && (i['name'] as String).toLowerCase().contains(name))
            .toList();
        return FakeReply(200, _page(filtered));
      }
      return other?.call(r) ?? FakeReply(404);
    });

Future<QueryBackend> _open(WidgetTester tester, {double width = 390, QueryBackend? backend, AgendaSnapshot? snapshot}) async {
  final b = backend ?? _backend();
  await pumpInScope(tester, LibraryPage(repository: LibraryRepository(dio: dioFor(b))), width: width, snapshot: snapshot);
  await _settle(tester);
  return b;
}

void main() {
  group('lista', () {
    for (final w in [320.0, 390.0, 1024.0]) {
      testWidgets('mostra os itens com o tipo escrito em $w px', (tester) async {
        await _open(tester, width: w);

        expect(find.text('3 itens no catálogo'), findsOneWidget);
        expect(find.text('Ferrugem asiática'), findsOneWidget);
        expect(find.descendant(of: find.byType(StatusBadge), matching: find.text('Doença')), findsOneWidget);
        expect(find.descendant(of: find.byType(StatusBadge), matching: find.text('Praga')), findsOneWidget);
        expect(find.text('Mostrando 1–3 de 3'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('nome de pior caso não estoura em 320 px', (tester) async {
      final longName = 'Podridão-radicular-causada-por-fungos-do-solo-em-lavouras-de-soja-sob-irrigação-por-pivô-central ' * 3;
      final backend = QueryBackend((r) => FakeReply(200, _page([_item(1, longName.trim(), 'DISEASE')])));
      await _open(tester, width: 320, backend: backend);

      expect(tester.takeException(), isNull);
    });

    testWidgets('vazio: explica e oferece cadastrar', (tester) async {
      final backend = QueryBackend((r) => FakeReply(200, _page(const [])));
      await _open(tester, backend: backend);

      expect(find.text('Nenhum item cadastrado'), findsOneWidget);
      expect(find.text('Cadastrar item'), findsNWidgets(2)); // ferramenta e estado vazio
    });

    testWidgets('filtro de tipo pede ao servidor só aquele tipo', (tester) async {
      final backend = await _open(tester);

      await tester.tap(find.widgetWithText(TypeChoice, 'Doença'));
      await _settle(tester);

      expect(backend.last.query['type'], 'DISEASE');
      expect(backend.last.query['page'], 0);
      expect(find.text('1 item no catálogo'), findsOneWidget);
      expect(find.text('Lagarta-do-cartucho'), findsNothing);
    });

    testWidgets('busca espera a pessoa parar de digitar e pede pelo nome', (tester) async {
      final backend = await _open(tester);
      final before = backend.requests.length;

      await tester.enterText(find.byType(TextField), 'lagarta');
      await tester.pump(const Duration(milliseconds: 200));
      expect(backend.requests.length, before); // ainda digitando

      await tester.pump(const Duration(milliseconds: 300));
      await _settle(tester);

      expect(backend.last.query['name'], 'lagarta');
      expect(find.text('Lagarta-do-cartucho'), findsOneWidget);
      expect(find.text('Ferrugem asiática'), findsNothing);
    });

    testWidgets('busca sem resultado: mensagem de filtro, não de catálogo vazio', (tester) async {
      await _open(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 500));
      await _settle(tester);

      expect(find.text('Nenhum item encontrado'), findsOneWidget);
      expect(find.text('Nenhum item com esse filtro'), findsOneWidget);
    });

    testWidgets('histórico longo pagina de 20 em 20', (tester) async {
      final backend = QueryBackend((r) {
        final page = r.query['page'] as int;
        return FakeReply(
          200,
          _page(
            [for (var i = 0; i < 20; i++) _item(page * 20 + i + 1, 'Item ${page * 20 + i + 1}', 'PEST')],
            page: page,
            total: 40,
            last: page == 1,
          ),
        );
      });
      await _open(tester, backend: backend);

      await _reveal(tester, find.text('Carregar mais'));
      expect(find.text('Mostrando 1–20 de 40'), findsOneWidget);
      await tester.tap(find.text('Carregar mais'));
      await _settle(tester);

      expect(backend.last.query['page'], 1);
      await _reveal(tester, find.textContaining('Mostrando 1–40'));
      expect(find.text('Mostrando 1–40 de 40'), findsOneWidget);
    });
  });

  group('sem sinal', () {
    testWidgets('mostra a cópia da agenda, só para ler, e desliga cadastrar', (tester) async {
      final backend = QueryBackend((r) => throw StateError('offline'));
      await _open(
        tester,
        backend: backend,
        snapshot: sampleSnapshot(library: const [
          LibraryItem(id: 1, name: 'Ferrugem asiática', type: 'DISEASE'),
          LibraryItem(id: 2, name: 'Lagarta-do-cartucho', type: 'PEST'),
        ]),
      );

      expect(find.textContaining('Sem sinal. Mostrando a cópia salva no aparelho'), findsOneWidget);
      expect(find.text('2 no aparelho'), findsOneWidget);
      expect(find.text('Ferrugem asiática'), findsOneWidget);
      expect(find.byTooltip('Excluir Ferrugem asiática'), findsNothing);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('a cópia respeita o filtro de tipo e a busca', (tester) async {
      final backend = QueryBackend((r) => throw StateError('offline'));
      await _open(
        tester,
        backend: backend,
        snapshot: sampleSnapshot(library: const [
          LibraryItem(id: 1, name: 'Ferrugem asiática', type: 'DISEASE'),
          LibraryItem(id: 2, name: 'Lagarta-do-cartucho', type: 'PEST'),
        ]),
      );

      await tester.tap(find.widgetWithText(TypeChoice, 'Praga'));
      await _settle(tester);

      expect(find.text('Lagarta-do-cartucho'), findsOneWidget);
      expect(find.text('Ferrugem asiática'), findsNothing);
    });

    testWidgets('sem cópia e sem sinal: diz que não há nada salvo', (tester) async {
      final backend = QueryBackend((r) => throw StateError('offline'));
      await _open(tester, backend: backend);

      expect(find.text('Nada salvo no aparelho'), findsOneWidget);
    });

    testWidgets('erro do servidor (não de rede) fica na tela com nova tentativa', (tester) async {
      final backend = QueryBackend((r) => FakeReply(500, {'message': 'Banco indisponível'}));
      await _open(tester, backend: backend);

      expect(find.text('Banco indisponível'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });

  group('cadastrar e editar', () {
    testWidgets('nome vazio: erro escrito no campo, nenhum pedido', (tester) async {
      final backend = await _open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);

      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(find.text('Digite o nome da praga, doença ou deficiência.'), findsOneWidget);
      expect(backend.where('POST', '/agricultural-libraries'), isEmpty);
    });

    testWidgets('cadastra com o tipo escolhido, volta com aviso e recarrega a lista e a agenda', (tester) async {
      final backend = _backend(other: (r) {
        if (r.method == 'POST') return FakeReply(201, _item(9, 'Mosca-branca', 'PEST'));
        return FakeReply(404);
      });
      final scope = await pumpInScope(
        tester,
        LibraryPage(repository: LibraryRepository(dio: dioFor(backend))),
      );
      await _settle(tester);
      final syncsBefore = scope.agendaSyncs;
      final listsBefore = backend.where('GET', '/agricultural-libraries').length;

      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);
      await tester.tap(find.widgetWithText(TypeChoice, 'Doença'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '  Mosca-branca ');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(backend.where('POST', '/agricultural-libraries').single.body, {'name': 'Mosca-branca', 'type': 'DISEASE'});
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Item salvo'), findsOneWidget);
      expect(backend.where('GET', '/agricultural-libraries').length, listsBefore + 1);
      expect(scope.agendaSyncs, syncsBefore + 1);
    });

    testWidgets('tocar no item abre a edição com os dados e salva por PUT', (tester) async {
      final backend = _backend(other: (r) {
        if (r.method == 'PUT') return FakeReply(200, _item(1, 'Ferrugem-asiática', 'DISEASE'));
        return FakeReply(404);
      });
      await _open(tester, backend: backend);

      await tester.tap(find.text('Ferrugem asiática'));
      await _settle(tester);
      expect(find.text('Editar item'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Ferrugem asiática'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Ferrugem-asiática');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      final put = backend.where('PUT', '/agricultural-libraries/1').single;
      expect(put.body, {'name': 'Ferrugem-asiática', 'type': 'DISEASE'});
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Item salvo'), findsOneWidget);
    });

    testWidgets('servidor recusa: mensagem dele aparece no formulário e nada se perde', (tester) async {
      final backend = _backend(other: (r) {
        if (r.method == 'POST') return FakeReply(409, {'message': 'Já existe um item com esse nome.'});
        return FakeReply(404);
      });
      await _open(tester, backend: backend);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'Lagarta');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(find.text('Já existe um item com esse nome.'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Lagarta'), findsOneWidget);
    });

    testWidgets('sem sinal ao salvar: texto de rede, formulário continua aberto', (tester) async {
      final backend = _backend(other: (r) => throw StateError('offline'));
      await _open(tester, backend: backend);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'Lagarta');
      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(find.textContaining('Sem sinal com o servidor'), findsOneWidget);
      expect(find.text('Salvar item'), findsOneWidget);
    });

    testWidgets('nome vazio é recusado mesmo com o campo fora da tela (letra grande, tela baixa)', (tester) async {
      final backend = await _open(tester, width: 320);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);
      tester.view.physicalSize = const Size(320, 330);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _settle(tester);

      await tester.tap(find.text('Salvar item'));
      await _settle(tester);

      expect(find.text('Digite o nome da praga, doença ou deficiência.'), findsOneWidget);
      expect(backend.where('POST', '/agricultural-libraries'), isEmpty);
    });

    testWidgets('formulário cabe em 320 px com o teclado de pior caso', (tester) async {
      await _open(tester, width: 320);
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar item'));
      await _settle(tester);

      expect(find.text('Deficiência'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('excluir', () {
    testWidgets('pede confirmação, e só depois de confirmar apaga e recarrega', (tester) async {
      final backend = _backend(other: (r) => r.method == 'DELETE' ? FakeReply(204) : FakeReply(404));
      await _open(tester, backend: backend);

      await tester.tap(find.byTooltip('Excluir Ferrugem asiática'));
      await _settle(tester);
      expect(find.text('Excluir item da biblioteca'), findsOneWidget);
      expect(backend.where('DELETE', '/agricultural-libraries/1'), isEmpty);

      await tester.tap(find.text('Excluir'));
      await _settle(tester);

      expect(backend.where('DELETE', '/agricultural-libraries/1'), hasLength(1));
      expect(find.text('Item excluído'), findsOneWidget);
    });

    testWidgets('cancelar não apaga nada', (tester) async {
      final backend = await _open(tester);

      await tester.tap(find.byTooltip('Excluir Ferrugem asiática'));
      await _settle(tester);
      await tester.tap(find.text('Cancelar'));
      await _settle(tester);

      expect(backend.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });

    testWidgets('falha ao excluir mostra o erro e mantém a lista', (tester) async {
      final backend = _backend(other: (r) => r.method == 'DELETE' ? FakeReply(404, {'message': 'Item não encontrado'}) : FakeReply(404));
      await _open(tester, backend: backend);

      await tester.tap(find.byTooltip('Excluir Ferrugem asiática'));
      await _settle(tester);
      await tester.tap(find.text('Excluir'));
      await _settle(tester);

      expect(find.text('Item não encontrado'), findsOneWidget);
      expect(find.text('Ferrugem asiática'), findsOneWidget);
    });
  });
}
