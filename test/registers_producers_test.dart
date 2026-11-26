import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/producers/producer_form_page.dart';
import 'package:safralogic_mobile/features/producers/producer_models.dart';
import 'package:safralogic_mobile/features/producers/producer_page.dart';
import 'package:safralogic_mobile/features/producers/producers_tab.dart';

import 'support/local_support.dart';
import 'support/register_local.dart';

void main() {
  late TestLocal local;
  late Repos repos;

  setUp(() {
    local = TestLocal();
    repos = Repos(local);
  });
  tearDown(() => local.close());

  group('lista de produtores', () {
    testWidgets('mostra a primeira página do aparelho com o total escrito', (tester) async {
      await tester.runAsync(() async {
        await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
        await seedRow(local, 'producers', producerJson(2, 'Bruno Lima', type: 'CNPJ'));
        await seedRow(local, 'farms', farmJson(5, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
        await seedRow(local, 'farms', farmJson(6, 'Santa Maria'), parentEntity: 'producers', parentId: 1);
      });
      await tester.pumpWidget(host(Scaffold(body: ProducersTab(repository: repos.producers))));
      await tester.pumpAndSettle();

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('2 fazendas'), findsOneWidget);
      expect(find.text('Mostrando 1–2 de 2'), findsOneWidget);
    });

    testWidgets('carrega mais pelo botão e mantém o total', (tester) async {
      await tester.runAsync(() async {
        for (var i = 1; i <= 25; i++) {
          await seedRow(local, 'producers', producerJson(i, 'Produtor ${i.toString().padLeft(2, '0')}'));
        }
      });
      await tester.pumpWidget(host(Scaffold(body: ProducersTab(repository: repos.producers))));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 1–20 de 25'), findsOneWidget);

      await tester.ensureVisible(find.text('Carregar mais'));
      await tester.pump();
      await tester.tap(find.text('Carregar mais'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 1–25 de 25'), findsOneWidget);
    });

    testWidgets('busca filtra no aparelho, sem acento', (tester) async {
      await tester.runAsync(() async {
        await seedRow(local, 'producers', producerJson(1, 'Ana Conceição'));
        await seedRow(local, 'producers', producerJson(2, 'Bruno Lima'));
      });
      await tester.pumpWidget(host(Scaffold(body: ProducersTab(repository: repos.producers))));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'conceicao');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('Ana Conceição'), findsOneWidget);
      expect(find.text('Bruno Lima'), findsNothing);
      expect(find.text('Mostrando 1–1 de 1'), findsOneWidget);
    });

    testWidgets('busca sem resultado diz o que foi procurado', (tester) async {
      await tester.runAsync(() => seedRow(local, 'producers', producerJson(1, 'Ana Souza')));
      await tester.pumpWidget(host(Scaffold(body: ProducersTab(repository: repos.producers))));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Nada encontrado para “zzz”'), findsOneWidget);
    });

    testWidgets('lista vazia oferece cadastrar', (tester) async {
      await tester.pumpWidget(host(Scaffold(body: ProducersTab(repository: repos.producers))));
      await tester.pumpAndSettle();

      expect(find.text('Nenhum produtor cadastrado'), findsOneWidget);
      expect(find.text('Cadastrar produtor'), findsOneWidget);
    });
  });

  group('formulário de produtor', () {
    Future<void> fill(WidgetTester tester, {String document = '52998224725'}) async {
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Carla Dias');
      await tester.enterText(fields.at(1), document);
      await tester.enterText(fields.at(3), 'carla@mail.com');
      await tester.pump();
    }

    testWidgets('mostra quantos itens faltam e as mensagens, sem gravar', (tester) async {
      await tester.pumpWidget(host(ProducerFormPage(repository: repos.producers)));

      expect(find.text('Faltam 3 itens para salvar o produtor: o nome, o e-mail e o CPF ou CNPJ.'), findsOneWidget);
      await tester.tap(find.text('Salvar produtor'));
      await tester.pump();

      expect(find.text('Digite o nome completo do produtor ou da empresa.'), findsOneWidget);
      expect(find.text('Digite o CPF (11 números) ou o CNPJ (14 números).'), findsOneWidget);
      expect(find.text('Digite o e-mail do produtor.'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('CPF com dígito verificador errado é recusado antes de gravar', (tester) async {
      await tester.pumpWidget(host(ProducerFormPage(repository: repos.producers)));
      await fill(tester, document: '52998224726');

      expect(find.text('Falta 1 item para salvar o produtor: o CPF ou CNPJ.'), findsOneWidget);
      await tester.tap(find.text('Salvar produtor'));
      await tester.pump();
      expect(find.text('Este CPF não é válido: confira os números digitados.'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('cria no aparelho, sem sinal: CPF só no pedido da fila e id negativo', (tester) async {
      Producer? result;
      await tester.pumpWidget(host(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<Producer>(MaterialPageRoute(
                builder: (_) => ProducerFormPage(repository: repos.producers),
              ));
            },
            child: const Text('abrir'),
          ),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await fill(tester);
      expect(find.text('Tudo pronto para salvar o produtor.'), findsOneWidget);

      await tester.tap(find.text('Salvar produtor'));
      await tester.pumpAndSettle();

      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(methodOf(entry), 'POST');
      expect(pathOf(entry), '/producers');
      final body = bodyOf(entry);
      expect(body['cpf'], '529.982.247-25');
      expect(body['name'], 'Carla Dias');
      expect(body['clientRequestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(result!.id, isNegative);
      expect(result!.documentType, 'CPF');

      final row = (await tester.runAsync(() => local.data.byId('producers', result!.id)))!;
      expect(row.containsKey('cpf'), isFalse, reason: 'o CPF não fica no registro mostrado');
      expect('$row', isNot(contains('529')));
    });

    testWidgets('cadastro que não subiu mostra o documento para corrigir', (tester) async {
      await tester.runAsync(() => seedRow(local, 'producers', producerJson(1, 'Ana Souza')));
      final producer = Producer.fromJson(producerJson(1, 'Ana Souza'));
      await tester.pumpWidget(host(ProducerFormPage(
        producer: producer,
        repository: repos.producers,
        unsentDocument: '529.982.247-25',
      )));

      expect(find.text('CPF ou CNPJ'), findsOneWidget);
      expect(find.text('529.982.247-25'), findsOneWidget);
    });

    testWidgets('edição não pede nem grava documento e vai como PUT', (tester) async {
      await tester.runAsync(() => seedRow(local, 'producers', producerJson(1, 'Ana Souza')));
      final producer = Producer.fromJson(producerJson(1, 'Ana Souza'));
      await tester.pumpWidget(host(ProducerFormPage(producer: producer, repository: repos.producers)));

      expect(find.text('CPF ou CNPJ'), findsNothing);
      expect(find.text('Tudo pronto para salvar o produtor.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Ana Souza Lima');
      await tester.tap(find.text('Salvar produtor'));
      await tester.pumpAndSettle();

      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(methodOf(entry), 'PUT');
      expect(pathOf(entry), '/producers/1');
      expect(bodyOf(entry).containsKey('cpf'), isFalse);
      expect(bodyOf(entry)['name'], 'Ana Souza Lima');
      final row = (await tester.runAsync(() => local.data.byId('producers', 1)))!;
      expect(row['name'], 'Ana Souza Lima');
    });
  });

  group('ficha do produtor', () {
    Future<void> seedAna(WidgetTester tester) => tester.runAsync(() async {
      await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
      await seedRow(local, 'farms', farmJson(5, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
      await seedRow(local, 'fields', fieldJson(7, farmId: 5), parentEntity: 'farms', parentId: 5);
      await seedRow(local, 'fields', fieldJson(8, farmId: 5, name: 'Talhão 13'), parentEntity: 'farms', parentId: 5);
    });

    Widget page() => host(ProducerPage(producerId: 1, repository: repos.producers, farms: repos.farms));

    testWidgets('nova fazenda atualiza a contagem do bloco Fazendas da ficha', (tester) async {
      await seedAna(tester);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('1 fazenda'), findsNothing); // nada sob o título
      expect(find.textContaining(RegExp(r'Fazendas\s+1')), findsOneWidget);

      await tester.tap(find.text('Nova fazenda'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Santa Luzia');
      await tester.enterText(find.byType(TextField).at(1), 'Goiânia');
      await tester.pump();
      await tester.ensureVisible(find.text('Escolher o estado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escolher o estado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Acre'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Salvar fazenda'));
      await tester.tap(find.text('Salvar fazenda'));
      await tester.pumpAndSettle();

      expect(find.textContaining(RegExp(r'Fazendas\s+2')), findsOneWidget);
    });

    testWidgets('mostra contato, fazendas do produtor e a contagem de talhões', (tester) async {
      await seedAna(tester);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('ana@mail.com'), findsOneWidget);
      expect(find.text('Boa Vista'), findsOneWidget);
      expect(find.text('2 talhões'), findsOneWidget);
    });

    testWidgets('excluir pede confirmação e só então grava; a cascata some do aparelho', (tester) async {
      await seedAna(tester);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir produtor'), findsWidgets);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(local.outbox), isEmpty);

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir produtor').last);
      await tester.pumpAndSettle();

      final queue = (await tester.runAsync(local.outbox))!;
      expect(queue.map((e) => '${methodOf(e)} ${pathOf(e)}'), [
        'DELETE /producers/1',
      ]);
      expect(await tester.runAsync(() => local.data.all('farms')), isEmpty);
      expect(await tester.runAsync(() => local.data.all('fields')), isEmpty);
      expect(await tester.runAsync(() => local.data.byId('producers', 1)), isNull);
    });

    testWidgets('produtor que não está no aparelho diz "não encontrado"', (tester) async {
      await tester.pumpWidget(host(ProducerPage(producerId: 7, repository: repos.producers, farms: repos.farms)));
      await tester.pumpAndSettle();

      expect(find.text('produtor não encontrado'), findsOneWidget);
    });
  });
}
