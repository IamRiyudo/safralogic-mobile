import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/alerts/alerts_controller.dart';
import 'package:safralogic_mobile/features/alerts/alerts_repository.dart';

import 'alerts_models_test.dart' show json;
import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;

void main() {
  late FakeBackend backend;
  late int unread;
  late List<Map<String, dynamic>> items;

  setUp(() {
    unread = 2;
    items = [json(id: 1), json(id: 2, read: true)];
    backend = FakeBackend((r) {
      if (r.path == '/alerts/unread-count') return FakeReply(200, {'count': unread});
      if (r.path == '/alerts') {
        return FakeReply(200, {
          'content': items,
          'page': {'number': 0, 'totalPages': 1, 'totalElements': items.length},
        });
      }
      if (r.path == '/alerts/read-all') {
        unread = 0;
        return FakeReply(200, {'updated': 2});
      }
      if (r.path == '/alerts/1/read') {
        unread = 1;
        return FakeReply(200, json(id: 1, read: true));
      }
      return FakeReply(404);
    });
  });

  AlertsController build() => AlertsController(AlertsRepository(dioFor(backend)));

  test('o repositório pede a página com o tamanho e o filtro do web', () async {
    final page = await AlertsRepository(dioFor(backend)).listPage(0, includeResolved: true);
    expect(backend.last.query, {'page': 0, 'size': 20, 'includeResolved': true});
    expect(page.items.length, 2);
  });

  test('lê a contagem de não lidos', () async {
    final c = build();
    await c.refreshCount();
    expect(c.unread, 2);
    expect(c.offline, isFalse);
  });

  test('sem sinal, mantém o último número e marca sem conexão', () async {
    final c = build();
    await c.refreshCount();
    backend.handler = (_) => throw StateError('offline');
    await c.refreshCount();
    expect(c.unread, 2);
    expect(c.offline, isTrue);
  });

  test('marcar um como lido derruba o número na hora e confirma no servidor', () async {
    final c = build();
    await c.refreshCount();
    await c.markRead(1);
    expect(c.unread, 1);
    expect(backend.requests.any((r) => r.method == 'PUT' && r.path == '/alerts/1/read'), isTrue);
  });

  test('marcar todos zera o número e devolve quantos foram marcados', () async {
    final c = build();
    await c.refreshCount();
    final updated = await c.markAllRead();
    expect(updated, 2);
    expect(c.unread, 0);
  });

  test('se marcar falha, o número volta ao que o servidor diz', () async {
    final c = build();
    await c.refreshCount();
    backend.handler = (r) => r.path == '/alerts/unread-count'
        ? FakeReply(200, {'count': 2})
        : throw StateError('offline');
    await expectLater(c.markRead(1), throwsA(anything));
    expect(c.unread, 2);
  });

  test('closeAccount esquece o número', () async {
    final c = build();
    await c.refreshCount();
    c.closeAccount();
    expect(c.unread, 0);
  });
}
