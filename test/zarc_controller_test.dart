import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_controller.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_models.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;
import 'zarc_models_test.dart' show window;

void main() {
  late FakeBackend backend;

  setUp(() {
    backend = FakeBackend((r) {
      if (r.path == '/fields/7/planting-window') {
        final soil = r.query['soilCode'];
        return FakeReply(200, window(source: soil == null ? 'LAB_REPORT' : 'INFORMED'));
      }
      return FakeReply(404);
    });
  });

  PlantingWindowController build() =>
      PlantingWindowController(PlantingWindowRepository(dioFor(backend)), fieldId: 7);

  test('carrega a janela do talhão', () async {
    final c = build();
    expect(c.loading, isFalse);
    final done = c.load();
    expect(c.loading, isTrue);
    await done;
    expect(c.loading, isFalse);
    expect(c.window!.status, PlantingWindowStatus.available);
    expect(backend.last.path, '/fields/7/planting-window');
    expect(backend.last.query.containsKey('soilCode'), isFalse);
  });

  test('escolher o grupo de solo refaz a consulta com soilCode e não grava nada', () async {
    final c = build();
    await c.load();
    await c.chooseSoil(1);
    expect(backend.last.query['soilCode'], 1);
    expect(backend.requests.every((r) => r.method == 'GET'), isTrue);
    expect(c.window!.soilSource, 'INFORMED');
    await c.chooseSoil(null);
    expect(backend.last.query.containsKey('soilCode'), isFalse);
  });

  test('sem sinal guarda o erro e mantém o que já tinha', () async {
    final c = build();
    await c.load();
    backend.handler = (_) => throw StateError('offline');
    await c.load();
    expect(c.error, isNotNull);
    expect(c.window, isNotNull);
  });

  test('resposta que chega fora de ordem é descartada', () async {
    final c = build();
    final first = c.chooseSoil(1);
    final second = c.chooseSoil(2);
    await Future.wait([first, second]);
    expect(c.soilCode, 2);
  });
}
