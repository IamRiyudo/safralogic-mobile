import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/format.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';

import 'support/fake_backend.dart';

void main() {
  test('a agenda baixa todas as páginas, sem cortar as operações mais novas', () async {
    final dir = await Directory.systemTemp.createTemp('agenda_paginas_');
    addTearDown(() => dir.delete(recursive: true));
    final backend = FakeBackend((request) {
      if (request.path != '/operations') {
        return FakeReply(200, {'content': const []});
      }
      final page = request.query['page'] as int;
      return FakeReply(200, {
        'content': [
          for (var i = page * 200; i < (page == 0 ? 200 : 300); i++)
            {
              'id': i,
              'fieldId': 3,
              'type': 'PLANTING',
              'status': 'PENDING',
              'date': '2026-11-05',
              'time': '07:30:00',
              'area': 1.0,
            },
        ],
        'page': {'number': page, 'totalPages': 2, 'totalElements': 300},
      });
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = backend;

    final snapshot = await AgendaRepository(
      dio: dio,
      store: JsonStore(() async => dir),
    ).sync();

    expect(snapshot.operations.map((o) => o.id), [for (var i = 0; i < 300; i++) i]);
    final asked = backend.requests.where((r) => r.path == '/operations');
    expect(asked.map((r) => r.query['page']), [0, 1]);
    expect(asked.first.query['sort'], ['date,asc', 'id,asc']);
  });

  test('lê uma operação como o backend devolve', () {
    final op = Operation.fromJson({
      'id': 7,
      'fieldId': 3,
      'type': 'SPRAYING',
      'status': 'PENDING',
      'date': '2026-11-05',
      'time': '07:30:00',
      'area': 12.5,
    });

    expect(op.type, OperationType.spraying);
    expect(op.pending, isTrue);
    expect(op.date, DateTime(2026, 11, 5));
    expect(shortTime(op.time), '07:30');
    expect(formatNumber(op.area), '12,5');
  });

  test('o retrato salvo no aparelho volta igual', () {
    final snap = AgendaSnapshot(
      syncedAt: DateTime(2026, 11, 4, 22),
      farms: const [Farm(id: 1, name: 'Fazenda Boa Vista', city: 'Rio Verde', state: 'GO')],
      fields: const [Field(id: 3, farmId: 1, identification: 'Talhão 1', area: 40)],
      operations: [
        Operation(id: 7, fieldId: 3, type: OperationType.liming, pending: false, date: DateTime(2026, 11, 3)),
      ],
      visits: [Visit(id: 9, fieldId: 3, title: 'Monitoramento', date: DateTime(2026, 11, 2), open: true, photoKeys: const ['fotos/a.jpg', 'fotos/b.jpg'])],
    );

    final back = AgendaSnapshot.fromJson(snap.toJson())!;

    expect(back.farms.single.place, 'Rio Verde - GO');
    expect(back.fields.single.area, 40);
    expect(back.operations.single.pending, isFalse);
    expect(back.visits.single.photoCount, 2);
  });

  test('números no formato brasileiro', () {
    expect(formatNumber(10), '10');
    expect(formatNumber(2.25), '2,25');
    expect(formatNumber(null), '-');
    expect(formatNumber(1234567.89), '1.234.567,89');
    expect(formatNumber(1000), '1.000');
    expect(formatNumber(-2500.5), '-2.500,5');
    expect(formatNumber(999), '999');
  });
}
