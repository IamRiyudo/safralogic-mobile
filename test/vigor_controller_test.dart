import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/cycle_models.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_controller.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_repository.dart';

import 'support/fake_backend.dart';

Map<String, Object?> _image(String date, double ndvi) => {
  'date': date,
  'ndvi': ndvi,
  'evi': ndvi * 0.7,
  'quality': 'CLEAR',
  'pixels': 25,
};

Map<String, Object?> _period(
  String label, {
  bool partial = false,
  List<Map<String, Object?>>? images,
}) => {
  'label': label,
  'start': '2026-09-20',
  'end': '2026-11-27',
  'partial': partial,
  'scenesTotal': 12,
  'scenesRead': partial ? 3 : 12,
  'scenesFailed': 0,
  'observations':
      images ?? [_image('2026-09-20', 0.2), _image('2026-10-01', 0.5)],
};

Map<String, Object?> _series({
  String availability = 'AVAILABLE',
  Map<String, Object?>? current,
}) => {
  'availability': availability,
  'reason': null,
  'source': {'name': 'Sentinel-2 L2A', 'resolutionMeters': 10},
  'readingArea': {
    'sideMeters': 50.0,
    'south': -18.9186,
    'west': -48.2782,
    'north': -18.9181,
    'east': -48.2777,
  },
  'current': availability == 'AVAILABLE'
      ? (current ?? _period('Servidor'))
      : null,
  'previous': null,
  'generatedAt': '2026-11-27T12:30:00Z',
};

Cycle _c(
  int id,
  String name,
  String start, {
  String? end,
  bool active = false,
}) => Cycle(
  id: id,
  fieldId: 7,
  name: name,
  startDate: DateTime.parse(start),
  endDate: end == null ? null : DateTime.parse(end),
  active: active,
);

void main() {
  late FakeBackend backend;
  late VigorController controller;

  final seasons = [
    _c(2, 'Soja 2026', '2026-09-20', active: true),
    _c(1, 'Soja 2025', '2025-09-20', end: '2026-03-10'),
  ];

  Future<void> setUpWith(
    FakeHandler handler, {
    List<Cycle>? cycles,
    int maxPolls = 8,
  }) async {
    backend = FakeBackend(handler);
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))
      ..httpClientAdapter = backend;
    controller = VigorController(
      VigorRepository(dio),
      fieldId: 7,
      cycles: cycles ?? seasons,
      today: DateTime(2026, 11, 27),
      pollInterval: const Duration(milliseconds: 5),
      maxPolls: maxPolls,
    );
    addTearDown(controller.dispose);
  }

  test(
    'começa carregando e pede a safra e a anterior, com o nome de cada uma',
    () async {
      await setUpWith((r) => FakeReply(200, _series()));
      expect(controller.state, VigorState.loading);

      await controller.load();

      expect(controller.state, VigorState.ready);
      final paths = backend.requests
          .map((r) => '${r.path}?${r.query['from']}..${r.query['to']}')
          .toList();
      expect(paths, contains('/ndvi/fields/7/series?2026-09-20..2026-11-27'));
      expect(paths, contains('/ndvi/fields/7/series?2025-09-20..2026-03-10'));
      expect(controller.series!.current!.label, 'Soja 2026');
      expect(controller.series!.previous!.label, 'Soja 2025');
    },
  );

  test('sem safra nenhuma, deixa o servidor escolher o período', () async {
    await setUpWith((r) => FakeReply(200, _series()), cycles: const []);
    await controller.load();
    expect(backend.requests.single.query, isEmpty);
    expect(controller.series!.current!.label, 'Servidor');
    expect(controller.series!.previous, isNull);
  });

  test(
    'parcial sem imagem: "lendo" e pergunta de novo até completar',
    () async {
      var calls = 0;
      await setUpWith((r) {
        if (r.query['from'] == '2025-09-20') return FakeReply(200, _series());
        calls++;
        return FakeReply(
          200,
          _series(
            current: calls < 3
                ? _period('S', partial: true, images: [])
                : _period('S'),
          ),
        );
      });
      await controller.load();
      expect(controller.state, VigorState.reading);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(controller.state, VigorState.ready);
      expect(calls, 3);
    },
  );

  test('desiste depois de 8 perguntas e oferece tentar de novo', () async {
    var calls = 0;
    await setUpWith((r) {
      if (r.query['from'] == '2025-09-20') return FakeReply(200, _series());
      calls++;
      return FakeReply(
        200,
        _series(current: _period('S', partial: true, images: [])),
      );
    }, maxPolls: 3);
    await controller.load();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(calls, 1 + 3);
    expect(controller.state, VigorState.gaveUp);

    await controller.retry();
    expect(controller.state, VigorState.reading);
  });

  test('parcial com algumas imagens já é pronta e segue completando', () async {
    await setUpWith(
      (r) => FakeReply(200, _series(current: _period('S', partial: true))),
      maxPolls: 1,
    );
    await controller.load();
    expect(controller.state, VigorState.ready);
    expect(controller.series!.current!.partial, isTrue);
  });

  test('período sem nenhuma imagem', () async {
    await setUpWith(
      (r) => FakeReply(200, _series(current: _period('S', images: []))),
    );
    await controller.load();
    expect(controller.state, VigorState.noImages);
  });

  test('desligado, sem ponto e indisponível', () async {
    await setUpWith((r) => FakeReply(200, _series(availability: 'DISABLED')));
    await controller.load();
    expect(controller.state, VigorState.disabled);

    await setUpWith(
      (r) => FakeReply(200, _series(availability: 'NO_LOCATION')),
    );
    await controller.load();
    expect(controller.state, VigorState.noLocation);

    await setUpWith(
      (r) => FakeReply(200, _series(availability: 'UNAVAILABLE')),
    );
    await controller.load();
    expect(controller.state, VigorState.unavailable);
  });

  test('sem conexão, escreve offline; erro do servidor, falha', () async {
    await setUpWith((r) => throw StateError('offline'));
    await controller.load();
    expect(controller.state, VigorState.offline);

    await setUpWith((r) => FakeReply(500, {'message': 'x'}));
    await controller.load();
    expect(controller.state, VigorState.failed);
  });

  test(
    'a safra anterior que falha não derruba a atual: segue sem comparação',
    () async {
      await setUpWith(
        (r) => r.query['from'] == '2025-09-20'
            ? FakeReply(500, {'message': 'x'})
            : FakeReply(200, _series()),
      );
      await controller.load();
      expect(controller.state, VigorState.ready);
      expect(controller.series!.previous, isNull);
    },
  );
}
