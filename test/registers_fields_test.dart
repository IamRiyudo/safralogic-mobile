import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/farms/farm_models.dart';
import 'package:safralogic_mobile/features/farms/farms_repository.dart';
import 'package:safralogic_mobile/features/field/field_form_page.dart';
import 'package:safralogic_mobile/features/field/field_repository.dart';

import 'support/register_backend.dart';

Widget _host(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

Map<String, Object?> _fieldJson(int id) => {
      'id': id,
      'farmId': 1,
      'identification': 'Talhão 12',
      'area': 150.5,
      'currentCrop': 'Soja',
      'soilType': 'Argiloso',
    };

void main() {
  final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));

  testWidgets('talhão novo: exige nome, área e solo e conta o que falta', (tester) async {
    final b = RegisterBackend((r) => (201, _fieldJson(5)));
    await tester.pumpWidget(_host(FieldFormPage(
      fixedFarm: farm,
      repository: FieldRepository(dio: b.dio),
    )));

    expect(find.text('Faltam 3 itens para salvar o talhão: o nome, a área e o tipo de solo.'), findsOneWidget);
    await tester.tap(find.text('Salvar talhão'));
    await tester.pump();

    expect(find.text('Dê um nome ao talhão, como "Talhão 12" ou "Pivô 1".'), findsOneWidget);
    expect(find.text('Digite a área do talhão em hectares.'), findsOneWidget);
    expect(find.text('Digite o tipo de solo.'), findsOneWidget);
    expect(b.requests, isEmpty);
  });

  testWidgets('área acima do que a coluna aguenta é recusada no campo, sem enviar', (tester) async {
    final b = RegisterBackend((r) => (201, _fieldJson(5)));
    await tester.pumpWidget(_host(FieldFormPage(
      fixedFarm: farm,
      repository: FieldRepository(dio: b.dio),
    )));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Talhão 1');
    await tester.enterText(fields.at(1), '100000000');
    await tester.enterText(fields.at(2), 'Argiloso');
    await tester.tap(find.text('Salvar talhão'));
    await tester.pump();

    expect(find.text('A área máxima é 99.999.999,9999 ha.'), findsOneWidget);
    expect(b.requests, isEmpty);

    // O limite em si passa.
    await tester.enterText(fields.at(1), '99999999,9999');
    await tester.pump();
    expect(find.text('A área máxima é 99.999.999,9999 ha.'), findsNothing);
  });

  testWidgets('área com vírgula vai como número e a fazenda fixa vai no corpo', (tester) async {
    final b = RegisterBackend((r) => (201, _fieldJson(5)));
    Field? saved;
    await tester.pumpWidget(_host(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            saved = await Navigator.of(context).push<Field>(MaterialPageRoute(
              builder: (_) => FieldFormPage(fixedFarm: farm, repository: FieldRepository(dio: b.dio)),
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

    expect(b.where('POST', '/fields').single.body, {
      'farmId': 1,
      'identification': 'Talhão 12',
      'area': 150.5,
      'soilType': 'Argiloso',
    });
    expect(saved?.id, 5);
  });

  testWidgets('edição preenche os campos e não manda a fazenda', (tester) async {
    final b = RegisterBackend((r) => (200, _fieldJson(5)));
    await tester.pumpWidget(_host(FieldFormPage(
      field: Field.fromJson(_fieldJson(5)),
      repository: FieldRepository(dio: b.dio),
    )));

    expect(find.text('Fazenda'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, '150,5');
    await tester.enterText(find.byType(TextField).at(1), '200');
    await tester.tap(find.text('Salvar talhão'));
    await tester.pumpAndSettle();

    final body = b.where('PUT', '/fields/5').single.body as Map;
    expect(body.containsKey('farmId'), isFalse);
    expect(body['area'], 200.0);
    expect(body['currentCrop'], 'Soja');
  });

  testWidgets('sem escolher a fazenda, o talhão novo não é enviado', (tester) async {
    final b = RegisterBackend((r) => (201, _fieldJson(5)));
    await tester.pumpWidget(_host(FieldFormPage(
      repository: FieldRepository(dio: b.dio),
      farms: FarmsRepository(dio: b.dio),
    )));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Talhão 12');
    await tester.enterText(fields.at(1), '10');
    await tester.enterText(fields.at(2), 'Argiloso');
    await tester.tap(find.text('Salvar talhão'));
    await tester.pump();

    expect(find.text('Escolha a fazenda do talhão.'), findsOneWidget);
    expect(b.requests, isEmpty);
  });

  testWidgets('excluir talhão: confirma, chama o servidor e devolve true', (tester) async {
    final b = RegisterBackend((r) => (204, null));
    bool? result;
    await tester.pumpWidget(_host(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await deleteFieldWithConfirm(
              context,
              Field.fromJson(_fieldJson(5)),
              repository: FieldRepository(dio: b.dio),
            );
          },
          child: const Text('apagar'),
        ),
      ),
    )));
    await tester.tap(find.text('apagar'));
    await tester.pumpAndSettle();
    expect(b.requests, isEmpty);

    await tester.tap(find.text('Excluir talhão').last);
    await tester.pumpAndSettle();
    expect(b.where('DELETE', '/fields/5'), hasLength(1));
    expect(result, isTrue);
  });

  testWidgets('recusa do servidor ao excluir talhão aparece escrita', (tester) async {
    final b = RegisterBackend((r) => (403, {'message': 'Sem permissão para excluir este talhão'}));
    bool? result;
    await tester.pumpWidget(_host(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await deleteFieldWithConfirm(
              context,
              Field.fromJson(_fieldJson(5)),
              repository: FieldRepository(dio: b.dio),
            );
          },
          child: const Text('apagar'),
        ),
      ),
    )));
    await tester.tap(find.text('apagar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir talhão').last);
    await tester.pumpAndSettle();

    expect(find.text('Sem permissão para excluir este talhão'), findsOneWidget);
    expect(result, isNull);
  });
}
