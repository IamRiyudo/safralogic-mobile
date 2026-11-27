import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_models.dart';

Map<String, Object?> _image(
  String date,
  double ndvi, {
  String quality = 'CLEAR',
  int pixels = 25,
}) => {
  'date': date,
  'ndvi': ndvi,
  'evi': ndvi * 0.7,
  'quality': quality,
  'pixels': pixels,
};

Map<String, Object?> _period({
  bool partial = false,
  List<Map<String, Object?>>? images,
}) => {
  'label': 'Soja 2026',
  'start': '2026-09-20',
  'end': '2026-11-27',
  'partial': partial,
  'scenesTotal': 12,
  'scenesRead': 3,
  'scenesFailed': 1,
  'observations': images ?? [_image('2026-09-20', 0.21)],
};

Map<String, Object?> _series({
  String availability = 'AVAILABLE',
  Object? current,
  Object? area,
}) => {
  'availability': availability,
  'reason': null,
  'source': {'name': 'Sentinel-2 L2A', 'resolutionMeters': 10},
  'readingArea':
      area ??
      {
        'sideMeters': 50.0,
        'south': -18.9186,
        'west': -48.2782,
        'north': -18.9181,
        'east': -48.2777,
      },
  'current': current ?? _period(),
  'previous': null,
  'generatedAt': '2026-11-27T12:30:00Z',
};

void main() {
  test('lê a série disponível com período, imagens e o quadrado lido', () {
    final s = VigorSeries.fromJson(_series());
    expect(s.availability, VigorAvailability.available);
    expect(s.source.name, 'Sentinel-2 L2A');
    expect(s.source.resolutionMeters, 10);
    expect(s.readingArea!.sideMeters, 50);
    expect(s.readingArea!.north, -18.9181);
    final p = s.current!;
    expect(p.label, 'Soja 2026');
    expect(p.start, DateTime.utc(2026, 9, 20));
    expect(p.scenesRead, 3);
    expect(p.scenesTotal, 12);
    expect(p.observations.single.quality, ImageQuality.clear);
    expect(p.observations.single.date, DateTime.utc(2026, 9, 20));
    expect(s.previous, isNull);
  });

  test('traduz cada disponibilidade e cada qualidade da imagem', () {
    expect(
      VigorSeries.fromJson(_series(availability: 'DISABLED', current: null))
          .availability,
      VigorAvailability.disabled,
    );
    expect(
      VigorSeries.fromJson(_series(availability: 'NO_LOCATION')).availability,
      VigorAvailability.noLocation,
    );
    expect(
      VigorSeries.fromJson(_series(availability: 'UNAVAILABLE')).availability,
      VigorAvailability.unavailable,
    );
    final p = VigorPeriod.fromJson(
      _period(
        images: [
          _image('2026-10-01', 0.3, quality: 'CLOUDY', pixels: 6),
          _image('2026-10-06', 0.2, quality: 'UNRELIABLE', pixels: 2),
        ],
      ),
    );
    expect(p.observations.map((o) => o.quality), [
      ImageQuality.cloudy,
      ImageQuality.unreliable,
    ]);
  });

  test('o índice escolhido devolve o valor certo da imagem', () {
    final o = VigorImage.fromJson(_image('2026-10-01', 0.8));
    expect(o.value(VigorIndex.ndvi), 0.8);
    expect(o.value(VigorIndex.evi), closeTo(0.56, 1e-9));
  });

  test('resposta sem quadrado ou sem período não quebra', () {
    final json = _series(availability: 'DISABLED')
      ..['readingArea'] = null
      ..['current'] = null;
    final s = VigorSeries.fromJson(json);
    expect(s.readingArea, isNull);
    expect(s.current, isNull);
  });
}
