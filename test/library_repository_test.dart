import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/library/library_repository.dart';
import 'package:safralogic_mobile/features/library/library_types.dart';

import 'support/fake_backend.dart';
import 'support/onda7_support.dart';

Map<String, dynamic> itemJson(int id, String name, String type) => {'id': id, 'name': name, 'type': type};

void main() {
  test('lista pede a página, 20 por página, por nome, e repassa tipo e busca', () async {
    final backend = QueryBackend((r) => FakeReply(200, {
          'content': [itemJson(1, 'Ferrugem asiática', 'DISEASE')],
          'number': 2,
          'totalElements': 41,
          'totalPages': 3,
          'last': true,
        }));
    final repo = LibraryRepository(dio: dioFor(backend));

    final page = await repo.listPage(2, type: LibraryType.disease, name: '  ferru ');

    expect(backend.last.path, '/agricultural-libraries');
    expect(backend.last.query, {'page': 2, 'size': 20, 'sort': 'name,asc', 'type': 'DISEASE', 'name': 'ferru'});
    expect(page.totalElements, 41);
    expect(page.items.single.name, 'Ferrugem asiática');
  });

  test('sem filtro, não manda tipo nem nome', () async {
    final backend = QueryBackend((r) => FakeReply(200, {'content': [], 'totalElements': 0, 'last': true}));
    await LibraryRepository(dio: dioFor(backend)).listPage(0);

    expect(backend.last.query, {'page': 0, 'size': 20, 'sort': 'name,asc'});
  });

  test('aceita lista simples como uma página única', () async {
    final backend = QueryBackend((r) => FakeReply(200, [itemJson(1, 'Lagarta', 'PEST')]));
    final page = await LibraryRepository(dio: dioFor(backend)).listPage(0);

    expect(page.items, hasLength(1));
    expect(page.isLast, isTrue);
  });

  test('criar, editar e excluir mandam nome sem espaço sobrando e o tipo da API', () async {
    final backend = QueryBackend((r) => switch (r.method) {
          'DELETE' => FakeReply(204),
          _ => FakeReply(200, itemJson(5, 'Lagarta', 'PEST')),
        });
    final repo = LibraryRepository(dio: dioFor(backend));

    await repo.create(name: ' Lagarta ', type: LibraryType.pest);
    expect(backend.last.method, 'POST');
    expect(backend.last.body, {'name': 'Lagarta', 'type': 'PEST'});

    await repo.update(5, name: 'Lagarta do cartucho', type: LibraryType.deficiency);
    expect(backend.last.method, 'PUT');
    expect(backend.last.path, '/agricultural-libraries/5');
    expect(backend.last.body, {'name': 'Lagarta do cartucho', 'type': 'DEFICIENCY'});

    await repo.delete(5);
    expect(backend.last.method, 'DELETE');
    expect(backend.last.path, '/agricultural-libraries/5');
  });

  test('erro do servidor sobe como DioException', () async {
    final backend = QueryBackend((r) => FakeReply(400, {'message': 'ruim'}));
    await expectLater(
      LibraryRepository(dio: dioFor(backend)).create(name: 'x', type: LibraryType.pest),
      throwsA(isA<DioException>()),
    );
  });
}
