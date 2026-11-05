import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/data/paged_list.dart';

PageResult<int> page(int number, List<int> items, {required bool last}) {
  return PageResult(
    items: items,
    totalElements: 3,
    pageNumber: number,
    isLast: last,
  );
}

void main() {
  test('lê a página do Spring, com lista vazia e sem o campo last', () {
    final result = PageResult<int>.fromJson(
      {
        'content': [
          {'v': 1},
        ],
        'number': 0,
        'totalPages': 2,
        'totalElements': 21,
      },
      (j) => j['v'] as int,
    );

    expect(result.items, [1]);
    expect(result.totalElements, 21);
    expect(result.isLast, isFalse);

    final empty = PageResult<int>.fromJson(const {}, (j) => 0);
    expect(empty.items, isEmpty);
    expect(empty.isLast, isTrue);
  });

  test('lê os totais dentro de page, o formato real do backend', () {
    final result = PageResult<int>.fromJson(
      {
        'content': [
          {'v': 1},
        ],
        'page': {'number': 0, 'totalPages': 3, 'totalElements': 45},
      },
      (j) => j['v'] as int,
    );

    expect(result.totalElements, 45);
    expect(result.isLast, isFalse);
  });

  test('acrescenta a página seguinte e para na última', () async {
    final asked = <int>[];
    final list = PagedList<int>((n) async {
      asked.add(n);
      return n == 0 ? page(0, [1, 2], last: false) : page(1, [3], last: true);
    });

    await list.refresh();
    await list.loadMore();
    await list.loadMore();

    expect(list.items, [1, 2, 3]);
    expect(list.hasMore, isFalse);
    expect(asked, [0, 1]);
  });

  test('falha na página seguinte mantém o que já carregou', () async {
    var fail = false;
    final list = PagedList<int>((n) async {
      if (fail) throw Exception('sem rede');
      return page(0, [1, 2], last: false);
    });

    await list.refresh();
    fail = true;
    await list.loadMore();

    expect(list.items, [1, 2]);
    expect(list.error, isNotNull);
    expect(list.hasMore, isTrue);
  });

  test('atualizar troca a lista em vez de duplicar', () async {
    final list = PagedList<int>((n) async => page(0, [1, 2], last: true));

    await list.refresh();
    await list.refresh();

    expect(list.items, [1, 2]);
  });
}
