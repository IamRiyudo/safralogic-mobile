import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/form_parts.dart';
import 'package:safralogic_mobile/features/agenda/models.dart' show Farm;
import 'package:safralogic_mobile/features/stock/stock_item_page.dart';
import 'package:safralogic_mobile/features/stock/stock_page.dart';
import 'package:safralogic_mobile/features/stock/stock_repository.dart';

import 'stock_controller_test.dart' show movement, page;
import 'stock_models_test.dart' show itemJson;
import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;
import 'support/text_fit.dart';

const _farms = [
  Farm(id: 2, name: 'Fazenda Boa Vista', city: 'Rio Verde', state: 'GO'),
];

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
  Widget Function(StockRepository) home,
  FakeHandler handler, {
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();
  final backend = FakeBackend(handler);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: home(StockRepository(dioFor(backend))),
    ),
  );
  await _io(tester);
  return backend;
}

FakeReply _list(RequestedLike r) => FakeReply(
  200,
  page(
    [
      itemJson(),
      {...itemJson(status: 'BELOW_MINIMUM'), 'id': 8, 'name': 'Glifosato'},
    ],
    elements: 41,
    total: 3,
  ),
);
typedef RequestedLike = RecordedRequest;

void main() {
  group('lista do estoque', () {
    for (final width in [320.0, 390.0]) {
      testWidgets(
        'em ${width.toInt()} px mostra o insumo, o saldo e a situação escritos, sem estouro',
        (tester) async {
          await _pump(
            tester,
            (repo) => StockPage(repository: repo, farms: () => _farms),
            _list,
            width: width,
          );
          expect(find.text('Estoque'), findsWidgets);
          expect(find.text('Ureia 45%'), findsOneWidget);
          expect(find.text('Fertilizantes, Fazenda Boa Vista'), findsWidgets);
          expect(find.text('1.250,5 kg'), findsWidgets);
          expect(find.text('Em estoque'), findsOneWidget);
          expect(find.text('Abaixo do mínimo'), findsWidgets);
          expect(find.text('Mostrando 1–2 de 41'), findsOneWidget);
          expect(find.text('Carregar mais'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(brokenWords(tester), isEmpty);
        },
      );
    }

    testWidgets('sem insumo nenhum diz o que é o estoque', (tester) async {
      await _pump(
        tester,
        (repo) => StockPage(repository: repo, farms: () => _farms),
        (r) => FakeReply(200, page([], elements: 0)),
      );
      expect(find.text('Nenhum insumo cadastrado'), findsOneWidget);
    });

    testWidgets('filtro sem resultado diz "Nenhum insumo encontrado"', (
      tester,
    ) async {
      final backend = await _pump(
        tester,
        (repo) => StockPage(repository: repo, farms: () => _farms),
        (r) {
          return r.query['belowMinimum'] == 'true'
              ? FakeReply(200, page([], elements: 0))
              : _list(r);
        },
      );
      await tester.tap(find.text('Só abaixo do mínimo'));
      await _io(tester);
      expect(backend.last.query['belowMinimum'], 'true');
      expect(find.text('Nenhum insumo encontrado'), findsOneWidget);
    });

    testWidgets('a fazenda escolhida vai ao servidor', (tester) async {
      final backend = await _pump(
        tester,
        (repo) => StockPage(repository: repo, farms: () => _farms),
        _list,
      );
      await tester.tap(find.text('Todas as fazendas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fazenda Boa Vista').last);
      await _io(tester);
      expect(backend.last.query['farmId'], 2);
    });

    testWidgets('sem sinal escreve "Sem conexão" e Tentar de novo refaz', (
      tester,
    ) async {
      var online = false;
      final backend = await _pump(
        tester,
        (repo) => StockPage(repository: repo, farms: () => _farms),
        (r) {
          if (!online) {
            throw DioException(
              requestOptions: RequestOptions(),
              type: DioExceptionType.connectionError,
            );
          }
          return _list(r);
        },
      );
      expect(find.textContaining('Sem conexão'), findsOneWidget);
      online = true;
      await tester.tap(find.text('Tentar de novo'));
      await _io(tester);
      expect(find.text('Ureia 45%'), findsOneWidget);
      expect(backend.requests.length, greaterThan(1));
    });
  });

  group('ficha do insumo', () {
    var balance = 100.0;
    FakeReply handler(RecordedRequest r) {
      if (r.method == 'GET' && r.path == '/inventory-items/7') {
        return FakeReply(200, {...itemJson(), 'balance': balance});
      }
      if (r.method == 'GET' && r.path == '/inventory-items/7/movements') {
        return FakeReply(
          200,
          page([
            movement(1),
            {
              'id': 2,
              'itemId': 7,
              'type': 'OUTPUT',
              'quantity': -40,
              'unitCost': 3.2,
              'totalCost': -128,
              'occurredOn': '2026-11-21',
              'operationId': 9,
              'operation': {
                'id': 9,
                'type': 'FERTILIZING',
                'date': '2026-11-16',
                'fieldId': 3,
                'fieldName': 'Talhão 01',
              },
            },
          ], elements: 2),
        );
      }
      if (r.method == 'POST' && r.path.endsWith('/entries')) {
        balance += (r.body as Map)['quantity'] as num;
        return FakeReply(201, movement(3));
      }
      if (r.method == 'POST' && r.path.endsWith('/adjustments')) {
        return FakeReply(422, {
          'messages': ['Não foi possível ajustar.'],
        });
      }
      return FakeReply(404, {'message': 'não achou'});
    }

    setUp(() => balance = 100);

    for (final width in [320.0, 390.0]) {
      testWidgets(
        'em ${width.toInt()} px: dados, extrato e as duas ações, sem estouro',
        (tester) async {
          await _pump(
            tester,
            (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
            handler,
            width: width,
          );
          expect(find.text('Ureia 45%'), findsWidgets);
          for (final label in [
            'Fazenda',
            'Grupo',
            'Unidade',
            'Saldo',
            'Situação',
            'Estoque mínimo',
            'Preço médio',
            'Valor em estoque',
          ]) {
            expect(find.text(label), findsOneWidget, reason: label);
          }
          expect(find.text('Fazenda Boa Vista'), findsOneWidget);
          expect(find.text('R\$ 3,40 por kg'), findsOneWidget);
          expect(find.text('Entrada'), findsOneWidget);
          expect(find.text('Saída por operação'), findsOneWidget);
          expect(
            find.text('Adubação de 16/11/2026, Talhão 01'),
            findsOneWidget,
          );
          expect(find.text('+10 kg'), findsOneWidget);
          expect(find.text('-40 kg'), findsOneWidget);
          final adjust = tester.getRect(
            find.widgetWithText(OutlinedButton, 'Ajustar estoque'),
          );
          final entry = tester.getRect(
            find.widgetWithText(FilledButton, 'Registrar entrada'),
          );
          expect(adjust.height, greaterThanOrEqualTo(44));
          expect(entry.height, greaterThanOrEqualTo(44));
          expect(
            adjust.width,
            closeTo(entry.width, 0.5),
            reason: 'botões do mesmo lugar, mesma largura',
          );
          expect(tester.takeException(), isNull);
          expect(brokenWords(tester), isEmpty);
        },
      );
    }

    testWidgets('insumo que não existe mais diz "Insumo não encontrado"', (
      tester,
    ) async {
      await _pump(
        tester,
        (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
        (r) => FakeReply(404, {'message': 'x'}),
      );
      expect(find.text('Insumo não encontrado'), findsOneWidget);
    });

    testWidgets('entrada: o que falta aparece escrito e nada é enviado', (
      tester,
    ) async {
      final backend = await _pump(
        tester,
        (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
        handler,
      );
      await tester.tap(find.text('Registrar entrada'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Registrar entrada').last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Digite a quantidade comprada.'), findsOneWidget);
      expect(find.text('Digite o preço de cada kg.'), findsOneWidget);
      expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets(
      'na entrada o rótulo de cada campo fica com o mesmo vão até o campo',
      (tester) async {
        await _pump(
          tester,
          (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
          handler,
        );
        await tester.tap(find.text('Registrar entrada'));
        await tester.pumpAndSettle();
        double gap(String label, Finder field) =>
            tester.getRect(field).top - tester.getRect(find.text(label)).bottom;
        final quantity = gap(
          'Quantidade (kg)',
          find.byKey(const ValueKey('entry-quantity')),
        );
        final price = gap(
          'Preço de cada kg (R\$)',
          find.byKey(const ValueKey('entry-price')),
        );
        final date = gap('Data da compra', find.byType(FieldBox));
        expect(price, closeTo(quantity, 0.5), reason: 'preço e quantidade');
        expect(
          date,
          closeTo(quantity, 0.5),
          reason: 'a data tem o mesmo vão dos outros campos',
        );
      },
    );

    testWidgets('no ajuste o rótulo e a dica ficam com o vão de 8 do campo', (tester) async {
      await _pump(tester, (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms), handler);
      await tester.tap(find.text('Ajustar estoque'));
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byKey(const ValueKey('adjust-counted')));
      final label = tester.getRect(find.text('Saldo contado (kg)'));
      final hint = tester.getRect(find.text('O que você contou no depósito, não a diferença.'));
      expect(field.top - label.bottom, closeTo(8, 0.5), reason: 'rótulo a 8 do campo');
      expect(hint.top - field.bottom, closeTo(8, 0.5), reason: 'dica a 8 do campo');
    });

    testWidgets('entrada válida envia, volta à ficha e mostra o novo saldo', (
      tester,
    ) async {
      final backend = await _pump(
        tester,
        (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
        handler,
      );
      await tester.tap(find.text('Registrar entrada'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('entry-quantity')),
        '50',
      );
      await tester.enterText(find.byKey(const ValueKey('entry-price')), '3,5');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Registrar entrada').last,
      );
      await _io(tester);
      await tester.pumpAndSettle();
      final post = backend.requests.firstWhere((r) => r.method == 'POST');
      expect((post.body as Map)['quantity'], 50);
      expect((post.body as Map)['unitCost'], 3.5);
      expect(find.text('150 kg'), findsOneWidget);
    });

    testWidgets(
      'ajuste: mostra a diferença, exige motivo e escreve o erro do servidor',
      (tester) async {
        await _pump(
          tester,
          (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
          handler,
        );
        await tester.tap(find.text('Ajustar estoque'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('adjust-counted')),
          '120',
        );
        await tester.pump();
        expect(find.text('O estoque ganha 20 kg.'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Registrar ajuste'));
        await tester.pumpAndSettle();
        expect(find.text('Diga o motivo do ajuste.'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('adjust-reason')),
          'Contagem do depósito',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Registrar ajuste'));
        await _io(tester);
        await tester.pumpAndSettle();
        expect(find.text('Não foi possível ajustar.'), findsOneWidget);
      },
    );

    testWidgets('ajuste igual ao saldo não há o que ajustar', (tester) async {
      await _pump(
        tester,
        (repo) => StockItemPage(itemId: 7, repository: repo, farms: () => _farms),
        handler,
      );
      await tester.tap(find.text('Ajustar estoque'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('adjust-counted')),
        '100',
      );
      await tester.enterText(find.byKey(const ValueKey('adjust-reason')), 'x');
      await tester.tap(find.widgetWithText(FilledButton, 'Registrar ajuste'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'O saldo contado é igual ao saldo do estoque; não há o que ajustar.',
        ),
        findsOneWidget,
      );
    });
  });
}
