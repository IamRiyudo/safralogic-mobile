import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/surface.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/cycles/cycle_models.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_repository.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_tab.dart';

import 'fake_backend.dart';
import 'text_fit.dart';

/// Um PNG transparente de 1 px: o tile "carregado" sem rede.
final _blankTile = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Sem rede de tiles nos testes: cada tile vem em branco.
class NoTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_blankTile);
}

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// As mesmas imagens que o web mediu (`measure-ndvi.mjs`): uma a cada 10 dias.
List<Map<String, Object?>> vigorImages(
  String start,
  List<double> values, {
  Map<int, String> quality = const {},
}) {
  final first = DateTime.parse(start);
  return [
    for (var i = 0; i < values.length; i++)
      {
        'date': _day(first.add(Duration(days: i * 10))),
        'ndvi': values[i],
        'evi': double.parse((values[i] * 0.7).toStringAsFixed(2)),
        'quality': quality[i] ?? 'CLEAR',
        'pixels': (quality[i] ?? 'CLEAR') == 'CLEAR' ? 25 : 6,
      },
  ];
}

Map<String, Object?> vigorPeriod(
  String label,
  String start,
  List<Map<String, Object?>> images, {
  bool partial = false,
  int scenesRead = 8,
  int scenesTotal = 8,
}) => {
  'label': label,
  'start': start,
  'end': '2026-11-27',
  'partial': partial,
  'scenesTotal': scenesTotal,
  'scenesRead': scenesRead,
  'scenesFailed': 0,
  'observations': images,
};

Map<String, Object?> vigorBody({
  String availability = 'AVAILABLE',
  Map<String, Object?>? current,
}) => {
  'availability': availability,
  'reason': null,
  'source': {'name': 'Sentinel-2 L2A', 'resolutionMeters': 10},
  'readingArea': availability == 'AVAILABLE' || availability == 'NO_LOCATION'
      ? {
          'sideMeters': 50.0,
          'south': -18.9186,
          'west': -48.2782,
          'north': -18.9181,
          'east': -48.2777,
        }
      : null,
  'current': availability == 'AVAILABLE' ? (current ?? vigorCurrent()) : null,
  'previous': null,
  'generatedAt': '2026-11-27T12:30:00Z',
};

Map<String, Object?> vigorCurrent() => vigorPeriod(
  'Servidor',
  '2026-09-20',
  vigorImages(
    '2026-09-20',
    [0.21, 0.35, 0.52, 0.66, 0.78, 0.74, 0.69, 0.6],
    quality: {5: 'CLOUDY'},
  ),
);

Map<String, Object?> vigorPrevious() => vigorPeriod(
  'Servidor',
  '2025-09-20',
  vigorImages('2025-09-20', [0.2, 0.38, 0.55, 0.7, 0.82, 0.85, 0.8, 0.7, 0.5]),
);

/// Resposta padrão do backend falso: a safra anterior para o período de 2025.
FakeReply vigorReply(RecordedRequest r) => FakeReply(
  200,
  vigorBody(current: r.query['from'] == '2025-09-20' ? vigorPrevious() : null),
);

final vigorField = const Field(
  id: 20,
  farmId: 10,
  identification: 'Talhão 1',
  area: 120.5,
  currentCrop: 'Soja',
  latitude: -18.91835,
  longitude: -48.27795,
);

const vigorFieldWithoutPoint = Field(
  id: 20,
  farmId: 10,
  identification: 'Talhão 1',
  area: 120.5,
  currentCrop: 'Soja',
);

final vigorCycles = [
  Cycle(
    id: 2,
    fieldId: 20,
    name: 'Soja 2026',
    startDate: DateTime(2026, 9, 20),
    active: true,
  ),
  Cycle(
    id: 1,
    fieldId: 20,
    name: 'Soja 2025',
    startDate: DateTime(2025, 9, 20),
    endDate: DateTime(2026, 3, 10),
    active: false,
  ),
];

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

class PumpedVigor {
  PumpedVigor(this.backend, this.opened, this.editTaps);

  final FakeBackend backend;
  final List<String> opened;
  final List<int> editTaps;
}

Future<PumpedVigor> pumpVigor(
  WidgetTester tester,
  FakeHandler handler, {
  double width = 390,
  Field? field,
  Duration pollInterval = const Duration(milliseconds: 20),
}) async {
  tester.view.physicalSize = Size(width, 4200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();
  final backend = FakeBackend(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://teste'))
    ..httpClientAdapter = backend;
  final opened = <String>[];
  final taps = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Surface(
            child: VigorTab(
              key: UniqueKey(),
              field: field ?? vigorField,
              repository: VigorRepository(dio),
              loadCycles: () async => vigorCycles,
              onEditPoint: () => taps.add(1),
              onOpenLink: (url) async => opened.add(url),
              tileProvider: NoTiles(),
              pollInterval: pollInterval,
              today: DateTime(2026, 11, 27),
            ),
          ),
        ),
      ),
    ),
  );
  await settle(tester);
  return PumpedVigor(backend, opened, taps);
}
