import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/stock/stock_controller.dart';
import 'package:safralogic_mobile/features/stock/stock_repository.dart';

import 'stock_models_test.dart' show itemJson;
import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;

Map<String, dynamic> page(
  List<Map<String, dynamic>> content, {
  int number = 0,
  int total = 1,
  int? elements,
}) => {
  'content': content,
  'page': {
    'number': number,
    'totalPages': total,
    'totalElements': elements ?? content.length,
  },
};

Map<String, dynamic> movement(int id) => {
  'id': id,
  'itemId': 7,
  'type': 'ENTRY',
  'quantity': 10,
  'unitCost': 2,
  'totalCost': 20,
  'occurredOn': '2026-11-20',
};

void main() {
  late FakeBackend backend;
  var balance = 100.0;

  setUp(() {
    balance = 100;
    backend = FakeBackend((r) {
      if (r.method == 'GET' && r.path == '/inventory-items') {
        return FakeReply(200, page([itemJson()], total: 3, elements: 41));
      }
      if (r.method == 'GET' && r.path == '/inventory-items/7') {
        return FakeReply(200, {...itemJson(), 'balance': balance});
      }
      if (r.method == 'GET' && r.path == '/inventory-items/7/movements') {
        return FakeReply(200, page([movement(1)], total: 2, elements: 21));
      }
      if (r.method == 'POST' && r.path == '/inventory-items/7/entries') {
        balance += 50;
        return FakeReply(201, movement(2));
      }
      if (r.method == 'POST' && r.path == '/inventory-items/7/adjustments') {
        return FakeReply(422, {
          'messages': ['O saldo contado é igual ao saldo.'],
        });
      }
      return FakeReply(404);
    });
  });

  StockRepository repo() => StockRepository(dioFor(backend));

  group('lista de insumos', () {
    test(
      'pede 20 por página, sem filtro, e mostra o total do servidor',
      () async {
        final c = StockListController(repo(), debounce: Duration.zero);
        await c.refresh();
        final q = backend.requests.first.query;
        expect(q['page'], 0);
        expect(q['size'], 20);
        expect(q.containsKey('query'), isFalse);
        expect(q.containsKey('farmId'), isFalse);
        expect(q.containsKey('belowMinimum'), isFalse);
        expect(c.items.total, 41);
        expect(c.items.items.single.name, 'Ureia 45%');
      },
    );

    test('filtros vão ao servidor e voltam à primeira página', () async {
      final c = StockListController(repo(), debounce: Duration.zero);
      await c.refresh();
      await c.setFarm(2);
      expect(backend.last.query['farmId'], 2);
      expect(backend.last.query['page'], 0);
      await c.setBelowMinimum(true);
      expect(backend.last.query['belowMinimum'], 'true');
      await c.setQuery('  ureia ');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(backend.last.query['query'], 'ureia');
      expect(c.filtering, isTrue);
    });

    test(
      'a busca espera uma pausa na digitação antes de ir ao servidor',
      () async {
        final c = StockListController(
          repo(),
          debounce: const Duration(milliseconds: 80),
        );
        await c.refresh();
        final before = backend.requests.length;
        c.setQuery('u');
        c.setQuery('ur');
        c.setQuery('ure');
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(backend.requests.length, before);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(backend.requests.length, before + 1);
        expect(backend.last.query['query'], 'ure');
      },
    );

    test(
      'sem sinal guarda o erro para a tela escrever "Sem conexão"',
      () async {
        backend.handler = (_) => throw DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionError,
        );
        final c = StockListController(repo(), debounce: Duration.zero);
        await c.refresh();
        expect(c.items.error, isNotNull);
        expect(c.items.items, isEmpty);
      },
    );
  });

  group('ficha do insumo', () {
    test('carrega o insumo e a primeira página do extrato', () async {
      final c = StockItemController(repo(), itemId: 7);
      await c.load();
      expect(c.item!.balance, 100);
      expect(c.movements.items.length, 1);
      expect(c.movements.total, 21);
      expect(
        backend.requests.any(
          (r) =>
              r.path == '/inventory-items/7/movements' && r.query['size'] == 20,
        ),
        isTrue,
      );
    });

    test('entrada envia os campos do web e atualiza saldo e extrato', () async {
      final c = StockItemController(repo(), itemId: 7);
      await c.load();
      await c.registerEntry(
        quantity: 50,
        unitCost: 3.5,
        date: DateTime(2026, 11, 20),
        note: ' NF 9 ',
      );
      final post = backend.requests.firstWhere((r) => r.method == 'POST');
      expect(post.body, {
        'quantity': 50,
        'unitCost': 3.5,
        'date': '2026-11-20',
        'note': 'NF 9',
      });
      expect(c.item!.balance, 150);
    });

    test('entrada sem observação não manda o campo', () async {
      final c = StockItemController(repo(), itemId: 7);
      await c.load();
      await c.registerEntry(
        quantity: 1,
        unitCost: 0,
        date: DateTime(2026, 11, 20),
      );
      expect(
        (backend.requests.firstWhere((r) => r.method == 'POST').body as Map)
            .containsKey('note'),
        isFalse,
      );
    });

    test('ajuste com erro do servidor lança e não muda o saldo', () async {
      final c = StockItemController(repo(), itemId: 7);
      await c.load();
      await expectLater(
        c.adjust(countedBalance: 100, reason: 'Contagem'),
        throwsA(isA<DioException>()),
      );
      expect(
        backend.requests
            .firstWhere((r) => r.path.endsWith('/adjustments'))
            .body,
        {'countedBalance': 100, 'reason': 'Contagem'},
      );
      expect(c.item!.balance, 100);
    });

    test('insumo inexistente vira "não encontrado"', () async {
      backend.handler = (r) => FakeReply(404, {'message': 'x'});
      final c = StockItemController(repo(), itemId: 7);
      await c.load();
      expect(c.notFound, isTrue);
    });
  });
}
