import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/visit/pending_visit.dart';

void main() {
  PendingVisit exemplo() => PendingVisit(
        localId: PendingVisit.newLocalId(),
        fieldId: 3,
        title: 'Monitoramento de pragas',
        date: DateTime(2026, 11, 5),
        createdAt: DateTime(2026, 11, 5, 9, 30),
        diagnostico: 'Lagarta no baixeiro',
        atividades: '  ',
        photos: const ['/app/visitas/a_0.jpg', '/app/visitas/a_1.jpg'],
      );

  test('cada visita ganha um identificador próprio do aparelho', () {
    expect(PendingVisit.newLocalId(), hasLength(32));
    expect(PendingVisit.newLocalId(), isNot(PendingVisit.newLocalId()));
  });

  test('o pedido ao backend leva só os campos preenchidos', () {
    final body = exemplo().toCreateRequest();

    expect(body['title'], 'Monitoramento de pragas');
    expect(body['date'], '2026-11-05');
    expect(body['diagnostico'], 'Lagarta no baixeiro');
    expect(body.containsKey('atividades'), isFalse);
  });

  test('o andamento do envio sobrevive ao app ser fechado', () {
    final v = exemplo()
      ..serverId = 42
      ..uploadedPhotos = 1
      ..createAttempted = true;

    final back = PendingVisit.fromJson(v.toJson());

    expect(back.serverId, 42);
    expect(back.photosLeft, 1);
    expect(back.createAttempted, isTrue);
    expect(back.statusLabel, 'Fotos 1/2');
  });
}
