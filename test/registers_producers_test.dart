import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/farms/farms_repository.dart';
import 'package:safralogic_mobile/features/producers/producer_form_page.dart';
import 'package:safralogic_mobile/features/producers/producer_models.dart';
import 'package:safralogic_mobile/features/producers/producer_page.dart';
import 'package:safralogic_mobile/features/producers/producers_repository.dart';
import 'package:safralogic_mobile/features/producers/producers_tab.dart';

import 'support/register_backend.dart';

Widget _host(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

void main() {
  group('lista de produtores', () {
    testWidgets('mostra a primeira página com o total escrito', (tester) async {
      final backend = RegisterBackend((r) => (
            200,
            page([producerJson(1, 'Ana Souza', farms: 2), producerJson(2, 'Bruno Lima', type: 'CNPJ')]),
          ));
      await tester.pumpWidget(_host(Scaffold(
        body: ProducersTab(repository: ProducersRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('2 fazendas'), findsOneWidget);
      expect(find.text('Mostrando 1–2 de 2'), findsOneWidget);
      expect(backend.requests.first.query['size'], 20);
    });

    testWidgets('carrega mais pelo botão e mantém o total', (tester) async {
      final backend = RegisterBackend((r) {
        final p = r.query['page'] as int;
        final items = p == 0
            ? [for (var i = 0; i < 20; i++) producerJson(i + 1, 'Produtor ${i + 1}')]
            : [for (var i = 20; i < 25; i++) producerJson(i + 1, 'Produtor ${i + 1}')];
        return (200, page(items, total: 25, number: p));
      });
      await tester.pumpWidget(_host(Scaffold(
        body: ProducersTab(repository: ProducersRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 1–20 de 25'), findsOneWidget);

      await tester.ensureVisible(find.text('Carregar mais'));
      await tester.pump();
      await tester.tap(find.text('Carregar mais'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 1–25 de 25'), findsOneWidget);
      expect(backend.requests.last.query['page'], 1);
    });

    testWidgets('busca usa o servidor com o termo digitado', (tester) async {
      final backend = RegisterBackend((r) => (200, page([producerJson(1, 'Ana Souza')])));
      await tester.pumpWidget(_host(Scaffold(
        body: ProducersTab(repository: ProducersRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'ana');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final search = backend.where('GET', '/producers/search').single;
      expect(search.query['query'], 'ana');
    });

    testWidgets('erro 404 do servidor vira aviso com nova tentativa, nunca lista vazia', (tester) async {
      final backend = RegisterBackend((r) => (404, {'message': 'Rota não encontrada'}));
      await tester.pumpWidget(_host(Scaffold(
        body: ProducersTab(repository: ProducersRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Rota não encontrada'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
      expect(find.text('Nenhum produtor cadastrado'), findsNothing);
    });

    testWidgets('lista vazia oferece cadastrar', (tester) async {
      final backend = RegisterBackend((r) => (200, page([])));
      await tester.pumpWidget(_host(Scaffold(
        body: ProducersTab(repository: ProducersRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Nenhum produtor cadastrado'), findsOneWidget);
      expect(find.text('Cadastrar produtor'), findsOneWidget);
    });
  });

  group('formulário de produtor', () {
    testWidgets('mostra quantos itens faltam e as mensagens, sem enviar', (tester) async {
      final backend = RegisterBackend((r) => (201, producerJson(9, 'X')));
      await tester.pumpWidget(_host(ProducerFormPage(repository: ProducersRepository(dio: backend.dio))));

      expect(find.text('Faltam 3 itens para salvar o produtor: o nome, o e-mail e o CPF ou CNPJ.'), findsOneWidget);
      await tester.tap(find.text('Salvar produtor'));
      await tester.pump();

      expect(find.text('Digite o nome completo do produtor ou da empresa.'), findsOneWidget);
      expect(find.text('Digite o CPF (11 números) ou o CNPJ (14 números).'), findsOneWidget);
      expect(find.text('Digite o e-mail do produtor.'), findsOneWidget);
      expect(backend.requests, isEmpty);
    });

    testWidgets('cria com CPF formatado e devolve o produtor', (tester) async {
      final backend = RegisterBackend((r) => (201, producerJson(9, 'Carla Dias')));
      Producer? result;
      await tester.pumpWidget(_host(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<Producer>(MaterialPageRoute(
                builder: (_) => ProducerFormPage(repository: ProducersRepository(dio: backend.dio)),
              ));
            },
            child: const Text('abrir'),
          ),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Carla Dias');
      await tester.enterText(fields.at(1), '52998224725');
      await tester.enterText(fields.at(3), 'carla@mail.com');
      await tester.pump();
      expect(find.text('Tudo pronto para salvar o produtor.'), findsOneWidget);

      await tester.tap(find.text('Salvar produtor'));
      await tester.pumpAndSettle();

      final post = backend.where('POST', '/producers').single;
      expect(post.body, {'name': 'Carla Dias', 'email': 'carla@mail.com', 'cpf': '529.982.247-25'});
      expect(result?.id, 9);
    });

    testWidgets('edição não pede nem envia documento', (tester) async {
      final backend = RegisterBackend((r) => (200, producerJson(1, 'Ana Souza')));
      final producer = Producer.fromJson(producerJson(1, 'Ana Souza'));
      await tester.pumpWidget(_host(ProducerFormPage(
        producer: producer,
        repository: ProducersRepository(dio: backend.dio),
      )));

      expect(find.text('CPF ou CNPJ'), findsNothing);
      expect(find.text('Tudo pronto para salvar o produtor.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Ana Souza Lima');
      await tester.tap(find.text('Salvar produtor'));
      await tester.pumpAndSettle();

      final put = backend.where('PUT', '/producers/1').single;
      expect((put.body as Map).containsKey('cpf'), isFalse);
      expect((put.body as Map).containsKey('cnpj'), isFalse);
      expect((put.body as Map)['name'], 'Ana Souza Lima');
    });

    testWidgets('erro do servidor aparece escrito e o formulário continua', (tester) async {
      final backend = RegisterBackend((r) => (409, {'message': 'Já existe produtor com este documento'}));
      await tester.pumpWidget(_host(ProducerFormPage(repository: ProducersRepository(dio: backend.dio))));
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Carla Dias');
      await tester.enterText(fields.at(1), '52998224725');
      await tester.enterText(fields.at(3), 'carla@mail.com');
      await tester.tap(find.text('Salvar produtor'));
      await tester.pumpAndSettle();

      expect(find.text('Já existe produtor com este documento'), findsOneWidget);
      expect(find.text('Salvar produtor'), findsOneWidget);
    });
  });

  group('ficha do produtor', () {
    RegisterBackend backend0({int deleteStatus = 204}) => RegisterBackend((r) {
          if (r.method == 'DELETE') {
            return (deleteStatus, deleteStatus == 204 ? null : {'message': 'Produtor tem fazendas com operações abertas'});
          }
          if (r.path == '/producers/1') return (200, producerJson(1, 'Ana Souza', farms: 1));
          if (r.path == '/farms') return (200, page([farmJson(5, 'Boa Vista', fields: 3)]));
          return (404, {'message': 'x'});
        });

    testWidgets('mostra contato, fazendas e filtra fazendas pelo produtor', (tester) async {
      final backend = backend0();
      await tester.pumpWidget(_host(ProducerPage(
        producerId: 1,
        repository: ProducersRepository(dio: backend.dio),
        farms: FarmsRepository(dio: backend.dio),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('ana@mail.com'), findsOneWidget);
      expect(find.text('Boa Vista'), findsOneWidget);
      expect(find.text('3 talhões'), findsOneWidget);
      expect(backend.where('GET', '/farms').single.query['producerId'], 1);
    });

    testWidgets('excluir pede confirmação e só então chama o servidor', (tester) async {
      final backend = backend0();
      await tester.pumpWidget(_host(ProducerPage(
        producerId: 1,
        repository: ProducersRepository(dio: backend.dio),
        farms: FarmsRepository(dio: backend.dio),
      )));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir produtor'), findsWidgets);
      expect(backend.where('DELETE', '/producers/1'), isEmpty);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(backend.where('DELETE', '/producers/1'), isEmpty);

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir produtor').last);
      await tester.pumpAndSettle();
      expect(backend.where('DELETE', '/producers/1'), hasLength(1));
    });

    testWidgets('recusa do servidor ao excluir fica escrita na ficha', (tester) async {
      final backend = backend0(deleteStatus: 409);
      await tester.pumpWidget(_host(ProducerPage(
        producerId: 1,
        repository: ProducersRepository(dio: backend.dio),
        farms: FarmsRepository(dio: backend.dio),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir produtor').last);
      await tester.pumpAndSettle();

      expect(find.text('Produtor tem fazendas com operações abertas'), findsOneWidget);
      expect(find.text('Ana Souza'), findsOneWidget);
    });

    testWidgets('404 na ficha diz "não encontrado" em vez de lista vazia', (tester) async {
      final backend = RegisterBackend((r) => (404, {'message': 'Produtor 7 não encontrado'}));
      await tester.pumpWidget(_host(ProducerPage(
        producerId: 7,
        repository: ProducersRepository(dio: backend.dio),
        farms: FarmsRepository(dio: backend.dio),
      )));
      await tester.pumpAndSettle();

      expect(find.text('produtor não encontrado'), findsOneWidget);
    });
  });
}
