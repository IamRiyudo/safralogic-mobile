import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/sent_toast_listener.dart';
import 'package:safralogic_mobile/features/cycles/cycles_tab.dart';
import 'package:safralogic_mobile/features/producers/producer_form_page.dart';
import 'package:safralogic_mobile/features/producers/producer_page.dart';

import 'support/onda4_support.dart';
import 'support/onda7_support.dart';
import 'support/local_support.dart';
import 'support/register_local.dart' hide host;

Widget _host(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

Widget _opener(Widget Function() page) => _host(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page())),
          child: const Text('abrir'),
        ),
      ),
    ));

void main() {
  late TestLocal local;
  late Repos repos;

  setUp(() {
    local = TestLocal();
    repos = Repos(local);
  });
  tearDown(() => local.close());

  testWidgets('salvar produtor: a tela fecha e o aviso "Produtor salvo" fica na tela de baixo', (tester) async {
    await tester.pumpWidget(_opener(() => ProducerFormPage(repository: repos.producers)));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Carla Dias');
    await tester.enterText(fields.at(1), '52998224725');
    await tester.enterText(fields.at(3), 'carla@mail.com');
    await tester.pump();
    await tester.tap(find.text('Salvar produtor'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Cadastrar produtor'), findsNothing, reason: 'a tela fechou');
    expect(find.text('Produtor salvo'), findsOneWidget);
    expect(find.text('Carla Dias'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
  });

  testWidgets('erro de formulário continua inline: nenhum toast', (tester) async {
    await tester.pumpWidget(_host(ProducerFormPage(repository: repos.producers)));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Carla Dias');
    await tester.enterText(fields.at(1), '52998224726');
    await tester.enterText(fields.at(3), 'carla@mail.com');
    await tester.tap(find.text('Salvar produtor'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Este CPF não é válido: confira os números digitados.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('excluir produtor: fecha a ficha e avisa "Produtor excluído"', (tester) async {
    await tester.runAsync(() async {
      await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
      await seedRow(local, 'farms', farmJson(5, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
    });
    await tester.pumpWidget(_opener(() => ProducerPage(
          producerId: 1,
          repository: repos.producers,
          farms: repos.farms,
        )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir produtor').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Ana Souza'), findsOneWidget, reason: 'só o nome do aviso; a ficha fechou');
    expect(find.text('Produtor excluído'), findsOneWidget);
  });

  testWidgets('iniciar safra: avisa "Safra iniciada" com o nome da safra', (tester) async {
    await tester.runAsync(() async {
      await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
      await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
      await seedRow(local, 'fields', fieldJson(3), parentEntity: 'farms', parentId: 1);
    });
    await pumpPage(tester, CyclesTab(fieldId: 3, culture: 'Soja', repository: repos.cycles));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Iniciar safra'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar safra').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Safra iniciada'), findsOneWidget);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text('Safra Soja 2026/27')), findsOneWidget);
  });

  group('fila sem sinal', () {
    Future<AppScope> open(WidgetTester tester) async {
      await pumpInScope(
        tester,
        const SentToastListener(child: Scaffold(body: Text('início'))),
      );
      return AppScope.of(tester.element(find.text('início')));
    }

    testWidgets('quando a fila envia sozinha, avisa uma vez o que subiu', (tester) async {
      final scope = await open(tester);
      scope.syncQueue.notices
        ..record('a', 'Plantio, Talhão 7')
        ..flush();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Enviado ao servidor'), findsOneWidget);
      expect(find.text('Plantio, Talhão 7'), findsOneWidget);

      // Sem novo envio, nada reaparece.
      scope.syncQueue.notices.flush();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('vários envios viram um aviso só, com a contagem', (tester) async {
      final scope = await open(tester);
      scope.visits.notices.record('v1', 'Visita 1');
      scope.syncQueue.notices
        ..record('o1', 'Plantio')
        ..record('o2', 'Colheita');
      scope.syncQueue.notices.flush();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('3 registros enviados ao servidor'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('envio que a tela esperou e já contou não é avisado de novo', (tester) async {
      final scope = await open(tester);
      scope.visits.notices.silence('v1');
      scope.visits.notices
        ..record('v1', 'Visita 1')
        ..flush();
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);

      // A tela desistiu de esperar: aí o envio é avisado.
      scope.visits.notices.silence('v2');
      scope.visits.announceWhenSent('v2');
      scope.visits.notices
        ..record('v2', 'Visita 2')
        ..flush();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Visita 2'), findsOneWidget);
    });
  });
}
