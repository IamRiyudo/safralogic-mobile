import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/farms/farm_models.dart';
import 'package:safralogic_mobile/features/field/field_form_page.dart';

import 'support/local_support.dart';
import 'support/register_local.dart';

void main() {
  late TestLocal local;
  late Repos repos;
  final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));

  setUp(() {
    local = TestLocal();
    repos = Repos(local);
  });
  tearDown(() => local.close());

  Future<void> seedFarm(WidgetTester tester) => tester.runAsync(() async {
    await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
    await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
  });

  testWidgets('talhão novo: exige nome, área e solo e conta o que falta', (tester) async {
    await tester.pumpWidget(host(FieldFormPage(fixedFarm: farm, repository: repos.fields)));

    expect(find.text('Faltam 3 itens para salvar o talhão: o nome, a área e o tipo de solo.'), findsOneWidget);
    await tester.tap(find.text('Salvar talhão'));
    await tester.pump();

    expect(find.text('Dê um nome ao talhão, como "Talhão 12" ou "Pivô 1".'), findsOneWidget);
    expect(find.text('Digite a área do talhão em hectares.'), findsOneWidget);
    expect(find.text('Digite o tipo de solo.'), findsOneWidget);
    expect(local.writes, 0);
  });

  testWidgets('área acima do que a coluna aguenta é recusada no campo, sem gravar', (tester) async {
    await tester.pumpWidget(host(FieldFormPage(fixedFarm: farm, repository: repos.fields)));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Talhão 1');
    await tester.enterText(fields.at(1), '100000000');
    await tester.enterText(fields.at(2), 'Argiloso');
    await tester.tap(find.text('Salvar talhão'));
    await tester.pump();

    expect(find.text('A área máxima é 99.999.999,9999 ha.'), findsOneWidget);
    expect(local.writes, 0);

    // O limite em si passa.
    await tester.enterText(fields.at(1), '99999999,9999');
    await tester.pump();
    expect(find.text('A área máxima é 99.999.999,9999 ha.'), findsNothing);
  });

  testWidgets('área com vírgula vai como número e a fazenda fixa vai no corpo', (tester) async {
    await seedFarm(tester);
    Field? saved;
    await tester.pumpWidget(host(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            saved = await Navigator.of(context).push<Field>(MaterialPageRoute(
              builder: (_) => FieldFormPage(fixedFarm: farm, repository: repos.fields),
            ));
          },
          child: const Text('abrir'),
        ),
      ),
    )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Talhão 12');
    await tester.enterText(fields.at(1), '150,5');
    await tester.enterText(fields.at(2), 'Argiloso');
    await tester.pump();
    expect(find.text('Tudo pronto para salvar o talhão.'), findsOneWidget);
    await tester.tap(find.text('Salvar talhão'));
    await tester.pumpAndSettle();

    final entry = (await tester.runAsync(local.outbox))!.single;
    expect(pathOf(entry), '/fields');
    expect(bodyOf(entry)['clientRequestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(bodyOf(entry)..remove('clientRequestId'), {
      'farmId': 1,
      'identification': 'Talhão 12',
      'area': 150.5,
      'soilType': 'Argiloso',
    });
    expect(saved!.id, isNegative);
    expect(saved!.farmId, 1);
  });

  testWidgets('edição preenche os campos e não manda a fazenda', (tester) async {
    await seedFarm(tester);
    await tester.runAsync(() => seedRow(local, 'fields', fieldJson(5), parentEntity: 'farms', parentId: 1));
    await tester.pumpWidget(host(FieldFormPage(field: Field.fromJson(fieldJson(5)), repository: repos.fields)));

    expect(find.text('Fazenda'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, '150,5');
    await tester.enterText(find.byType(TextField).at(1), '200');
    await tester.tap(find.text('Salvar talhão'));
    await tester.pumpAndSettle();

    final entry = (await tester.runAsync(local.outbox))!.single;
    expect(methodOf(entry), 'PUT');
    expect(pathOf(entry), '/fields/5');
    expect(bodyOf(entry).containsKey('farmId'), isFalse);
    expect(bodyOf(entry)['area'], 200.0);
    expect(bodyOf(entry)['currentCrop'], 'Soja');
  });

  testWidgets('sem escolher a fazenda, o talhão novo não é gravado', (tester) async {
    await tester.pumpWidget(host(FieldFormPage(repository: repos.fields, farms: repos.farms)));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Talhão 12');
    await tester.enterText(fields.at(1), '10');
    await tester.enterText(fields.at(2), 'Argiloso');
    await tester.tap(find.text('Salvar talhão'));
    await tester.pump();

    expect(find.text('Escolha a fazenda do talhão.'), findsOneWidget);
    expect(local.writes, 0);
  });

  testWidgets('excluir talhão: confirma, grava no aparelho e devolve true', (tester) async {
    await seedFarm(tester);
    await tester.runAsync(() async {
      await seedRow(local, 'fields', fieldJson(5), parentEntity: 'farms', parentId: 1);
      await seedRow(local, 'operations', {'id': 90, 'fieldId': 5, 'date': '2026-11-20'}, parentEntity: 'fields', parentId: 5);
    });
    bool? result;
    await tester.pumpWidget(host(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await deleteFieldWithConfirm(
              context,
              Field.fromJson(fieldJson(5)),
              repository: repos.fields,
            );
          },
          child: const Text('apagar'),
        ),
      ),
    )));
    await tester.tap(find.text('apagar'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(local.outbox), isEmpty);

    await tester.tap(find.text('Excluir talhão').last);
    await tester.pumpAndSettle();
    final queue = (await tester.runAsync(local.outbox))!;
    expect(queue.map((e) => '${methodOf(e)} ${pathOf(e)}'), ['DELETE /operations/90', 'DELETE /fields/5']);
    expect(await tester.runAsync(() => local.data.byId('fields', 5)), isNull);
    expect(result, isTrue);
  });
}
