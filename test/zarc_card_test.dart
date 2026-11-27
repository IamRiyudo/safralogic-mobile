import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_card.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;
import 'support/text_fit.dart';
import 'zarc_models_test.dart' show window;

Future<void> _io(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<FakeBackend> _pump(
  WidgetTester tester,
  FakeHandler handler, {
  double width = 390,
  DateTime? planting,
  VoidCallback? onDefineCrop,
  VoidCallback? onCheckFarm,
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();
  final backend = FakeBackend(handler);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: PlantingWindowCard(
            key: UniqueKey(),
            fieldId: 7,
            repository: PlantingWindowRepository(dioFor(backend)),
            today: DateTime(2026, 11, 27),
            plantingDate: planting,
            onDefineCrop: onDefineCrop,
            onCheckFarm: onCheckFarm,
          ),
        ),
      ),
    ),
  );
  await _io(tester);
  return backend;
}

FakeHandler _ok(Map<String, dynamic> body) =>
    (r) => FakeReply(200, body);

void main() {
  for (final width in [320.0, 390.0]) {
    group('largura ${width.toInt()}', () {
      testWidgets(
        'janela disponível: dados, risco hoje, régua e legenda, sem estouro',
        (tester) async {
          await _pump(
            tester,
            _ok(window()),
            width: width,
            planting: DateTime(2026, 12, 5),
          );
          expect(find.text('Janela de plantio'), findsWidgets);
          expect(find.text('Uberlândia (MG)'), findsOneWidget);
          expect(
            find.text('Novembro, do dia 21 ao fim do mês'),
            findsOneWidget,
          );
          expect(find.text('Risco de perda de 40%'), findsWidgets);
          expect(
            find.text('Calculado do laudo de solo, camada de 0 a 40 cm.'),
            findsOneWidget,
          );
          expect(
            find.text(
              'Portaria 398, de 11/11/2026, safra 2026/2027. Tábua de Risco do ZARC, Ministério da Agricultura e Pecuária, dados abertos.',
            ),
            findsOneWidget,
          );
          expect(find.text('Plantio agendado'), findsWidgets);
          expect(find.text('05/12/2026'), findsOneWidget);
          expect(
            find.bySemanticsLabel(
              'Novembro, do dia 21 ao fim do mês: risco de perda de 40%, hoje',
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          expect(brokenWords(tester), isEmpty);
        },
      );

      testWidgets('o decêndio sem indicação traz o traço e o aviso em âmbar', (
        tester,
      ) async {
        await _pump(tester, _ok(window()), width: width);
        expect(find.text('–'), findsWidgets);
        // Hoje é 27/11 (decêndio 33, risco 40); o grupo II não tem risco nenhum.
        await tester.tap(find.text('Grupo I'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Grupo II').last);
        await tester.pumpAndSettle();
        expect(find.text('Sem indicação de plantio'), findsWidgets);
      });
    });
  }

  group('escolha de grupo de solo e de cultivar', () {
    Map<String, dynamic> saved() {
      final w = window(source: 'SAVED');
      (w['profile'] as Map)['soilCode'] = 2;
      return w;
    }

    testWidgets(
      'solo salvo no talhão aparece escrito no seletor, com o texto verdadeiro',
      (tester) async {
        await _pump(tester, _ok(saved()));
        expect(find.text('Escolha o grupo de solo'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('field-Grupo de solo')),
            matching: find.text('Solo tipo 2'),
          ),
          findsOneWidget,
        );
        expect(
          find.text('Escolhido por você e salvo no talhão.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('sem solo escolhido nem salvo, não há texto de origem', (
      tester,
    ) async {
      await _pump(tester, _ok(window(source: null)));
      expect(find.text('Escolha o grupo de solo'), findsOneWidget);
      expect(find.textContaining('Escolhido por você'), findsNothing);
      expect(find.textContaining('salvo no talhão'), findsNothing);
    });

    testWidgets(
      'escolher o solo diz que vale só para esta consulta e não promete gravar',
      (tester) async {
        final backend = await _pump(tester, (r) {
          final informed = r.query['soilCode'] != null;
          return FakeReply(
            200,
            window(source: informed ? 'INFORMED' : 'LAB_REPORT'),
          );
        });
        await tester.tap(find.byKey(const ValueKey('field-Grupo de solo')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Solo tipo 1').last);
        await _io(tester);
        expect(backend.requests.last.query['soilCode'], 1);
        expect(
          find.text(
            'Escolhido por você, só para esta consulta; não muda o talhão.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('salvo no talhão'), findsNothing);
      },
    );

    for (final width in [320.0, 390.0]) {
      testWidgets(
        'em ${width.toInt()} px o campo de escolha tem rótulo em cima, largura inteira, 48 de altura e uma linha',
        (tester) async {
          await _pump(tester, _ok(window(source: null)), width: width);
          for (final label in ['Grupo de solo', 'Grupo da cultivar']) {
            final field = tester.getRect(find.byKey(ValueKey('field-$label')));
            final title = tester.getRect(find.text(label).first);
            final card = tester.getRect(find.byType(PlantingWindowCard));
            expect(
              title.bottom,
              lessThanOrEqualTo(field.top),
              reason: '$label: rótulo em cima do campo',
            );
            expect(field.height, 48, reason: '$label: 48 de altura');
            expect(
              field.left - card.left,
              closeTo(16, 0.5),
              reason: '$label: começa no recuo da caixa',
            );
            expect(
              card.right - field.right,
              closeTo(16, 0.5),
              reason: '$label: vai até o recuo da caixa',
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  testWidgets('cada estado do ZARC diz o que falta e a próxima ação', (
    tester,
  ) async {
    var defined = 0;
    var checked = 0;
    await _pump(
      tester,
      _ok(window(status: 'CROP_NOT_SET', crops: [])),
      onDefineCrop: () => defined++,
    );
    expect(find.text('Este talhão está sem cultura'), findsOneWidget);
    await tester.tap(find.text('Informar a cultura'));
    expect(defined, 1);

    await _pump(
      tester,
      _ok(window(status: 'MUNICIPALITY_NOT_FOUND', crops: [])),
      onCheckFarm: () => checked++,
    );
    expect(
      find.text('Não achamos o município da fazenda no ZARC'),
      findsOneWidget,
    );
    await tester.tap(find.text('Conferir a fazenda'));
    expect(checked, 1);

    await _pump(tester, _ok(window(status: 'CROP_NOT_ZONED', crops: [])));
    expect(find.text('Sem janela de plantio para Soja'), findsOneWidget);

    await _pump(tester, _ok(window(status: 'SOURCE_NOT_LOADED', crops: [])));
    expect(
      find.text('A tabela do ZARC ainda não está disponível'),
      findsOneWidget,
    );

    await _pump(tester, _ok(window(status: 'SOIL_NOT_ZONABLE', crops: [])));
    expect(
      find.text('O solo deste talhão não tem indicação no ZARC'),
      findsOneWidget,
    );

    await _pump(tester, _ok(window(status: 'NO_WINDOW', crops: [])));
    expect(
      find.textContaining(
        'O ZARC não indica plantio de Soja em Uberlândia, MG para este solo.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('falta o solo: explica e deixa escolher o grupo, sem gravar', (
    tester,
  ) async {
    final backend = await _pump(
      tester,
      _ok(window(status: 'SOIL_DATA_MISSING', crops: [])),
    );
    expect(
      find.textContaining('Falta o grupo de solo do talhão.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Escolha o grupo de solo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solo tipo 1'));
    await _io(tester);
    expect(backend.last.query['soilCode'], 1);
    expect(backend.requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('sem sinal: "Sem conexão" escrito e Tentar de novo refaz', (
    tester,
  ) async {
    final backend = await _pump(tester, (_) => throw StateError('offline'));
    expect(find.text('Sem conexão'), findsOneWidget);
    backend.handler = _ok(window());
    await tester.tap(find.text('Tentar de novo'));
    await _io(tester);
    expect(find.text('Uberlândia (MG)'), findsOneWidget);
  });

  testWidgets('erro do servidor mostra a mensagem dele', (tester) async {
    await _pump(tester, (_) => FakeReply(500, {'message': 'Falha interna'}));
    expect(find.text('Falha interna'), findsOneWidget);
  });
}
