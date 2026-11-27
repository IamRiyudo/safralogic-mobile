import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/field/field_repository.dart';

import 'support/local_support.dart';
import 'support/register_local.dart';

void main() {
  test('o talhão lê o ponto marcado; sem ele, vem nulo', () {
    final com = Field.fromJson({
      ...fieldJson(3),
      'latitude': -18.91835,
      'longitude': -48.27795,
    });
    expect(com.latitude, -18.91835);
    expect(com.longitude, -48.27795);
    expect(com.hasLocation, isTrue);
    final sem = Field.fromJson(fieldJson(3));
    expect(sem.latitude, isNull);
    expect(sem.hasLocation, isFalse);
    expect(
      Field.fromJson({...fieldJson(3), 'latitude': -1.5, 'longitude': -2.5})
          .toJson()['latitude'],
      -1.5,
    );
  });

  test(
    'a fazenda do talhão leva a sede, para o mapa do ponto começar nela',
    () {
      final farm = Farm.fromJson({
        ...farmJson(1, 'Boa Vista', lat: -17.8, lon: -50.9),
      });
      expect(farm.latitude, -17.8);
      expect(farm.longitude, -50.9);
      expect(Farm.fromJson(farmJson(1, 'Boa Vista')).latitude, isNull);
    },
  );

  test('marcar o ponto grava no aparelho e entra na fila como PATCH /fields/{id}/location', () async {
    final local = TestLocal();
    addTearDown(local.close);
    await seedRow(local, 'farms', farmJson(1, 'Boa Vista'));
    await seedRow(
      local,
      'fields',
      fieldJson(3),
      parentEntity: 'farms',
      parentId: 1,
    );
    final repository = FieldRepository(local.data);

    final saved = await repository.saveLocation(
      3,
      latitude: -18.91835,
      longitude: -48.27795,
    );

    expect(saved.latitude, -18.91835);
    expect((await repository.find(3))!.longitude, -48.27795);
    final queue = await local.outbox();
    expect(queue, hasLength(1));
    final payload =
        jsonDecode(queue.single.payloadJson) as Map<String, dynamic>;
    expect(payload['method'], 'PATCH');
    expect(payload['path'], '/fields/3/location');
    expect(payload['body'], {'latitude': -18.91835, 'longitude': -48.27795});
    expect(queue.single.kind, 'location');
  });
}
