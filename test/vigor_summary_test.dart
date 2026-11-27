import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_models.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_summary.dart';

VigorImage _img(
  DateTime date,
  double ndvi, [
  ImageQuality q = ImageQuality.clear,
]) =>
    VigorImage(date: date, ndvi: ndvi, evi: ndvi * 0.7, quality: q, pixels: 25);

VigorPeriod _period(
  DateTime start,
  List<VigorImage> images, {
  String label = 'Safra',
}) => VigorPeriod(
  label: label,
  start: start,
  end: start.add(const Duration(days: 90)),
  partial: false,
  scenesTotal: images.length,
  scenesRead: images.length,
  scenesFailed: 0,
  observations: images,
);

final _s = DateTime.utc(2026, 9, 20);
DateTime _d(int days) => _s.add(Duration(days: days));

void main() {
  group('uma imagem por data', () {
    test('duas passagens no mesmo dia ficam numa, preferindo a sem nuvem', () {
      final p = _period(_s, [
        _img(_d(10), 0.2, ImageQuality.cloudy),
        _img(_d(10), 0.4),
        _img(_d(5), 0.3),
      ]);
      final one = oneImagePerDate(p);
      expect(one.observations.map((o) => o.value(VigorIndex.ndvi)), [0.3, 0.4]);
    });

    test('só a imagem sem nuvem entra na leitura', () {
      final p = _period(_s, [
        _img(_d(0), 0.2),
        _img(_d(5), 0.5, ImageQuality.cloudy),
      ]);
      expect(clearImages(p), hasLength(1));
    });

    test('conta os dias desde o início da safra', () {
      expect(daysSince(_s, _d(35)), 35);
    });
  });

  group('frase do vigor', () {
    test('com menos de 2 imagens sem nuvem diz que faltam imagens', () {
      final f = vigorSentence(
        _period(_s, [_img(_d(0), 0.5)]),
        null,
        VigorIndex.ndvi,
      );
      expect(
        f.title,
        'Poucas imagens sem nuvem para dizer se o vigor subiu ou caiu',
      );
      expect(f.comparison, isNull);
    });

    test('queda: compara as 2 últimas com as 2 anteriores quando há 4', () {
      final p = _period(_s, [
        _img(_d(0), 0.8),
        _img(_d(5), 0.8),
        _img(_d(10), 0.6),
        _img(_d(15), 0.6),
      ]);
      final f = vigorSentence(p, null, VigorIndex.ndvi);
      expect(f.title, 'Queda de 25% nas últimas 2 imagens, de 0,80 para 0,60');
    });

    test('alta: com 2 ou 3 imagens compara a última com a anterior', () {
      final p = _period(_s, [_img(_d(0), 0.4), _img(_d(5), 0.5)]);
      final f = vigorSentence(p, null, VigorIndex.ndvi);
      expect(f.title, 'Alta de 25% na última imagem, de 0,40 para 0,50');
    });

    test('variação menor que 5% é estável', () {
      final p = _period(_s, [_img(_d(0), 0.70), _img(_d(5), 0.71)]);
      expect(
        vigorSentence(p, null, VigorIndex.ndvi).title,
        'Vigor estável na última imagem, em 0,71',
      );
    });

    test('o EVI usa o próprio valor', () {
      final p = _period(_s, [_img(_d(0), 0.8), _img(_d(5), 0.4)]);
      expect(
        vigorSentence(p, null, VigorIndex.evi).title,
        'Queda de 50% na última imagem, de 0,56 para 0,28',
      );
    });

    test(
      'compara com a safra anterior na mesma época (até 8 dias de diferença)',
      () {
        final atual = _period(_s, [_img(_d(0), 0.4), _img(_d(40), 0.6)]);
        final ant = _period(DateTime.utc(2025, 9, 20), [
          _img(DateTime.utc(2025, 9, 20).add(const Duration(days: 43)), 0.8),
        ]);
        final f = vigorSentence(atual, ant, VigorIndex.ndvi);
        expect(
          f.comparison,
          'No período anterior, nesta mesma época, estava em 0,80 (25% abaixo)',
        );
      },
    );

    test('sem imagem comparável na safra anterior, não compara', () {
      final atual = _period(_s, [_img(_d(0), 0.4), _img(_d(40), 0.6)]);
      final ant = _period(DateTime.utc(2025, 9, 20), [
        _img(DateTime.utc(2025, 9, 20).add(const Duration(days: 90)), 0.8),
      ]);
      expect(vigorSentence(atual, ant, VigorIndex.ndvi).comparison, isNull);
    });

    test('igual à safra anterior', () {
      final atual = _period(_s, [_img(_d(0), 0.4), _img(_d(40), 0.6)]);
      final ant = _period(DateTime.utc(2025, 9, 20), [
        _img(DateTime.utc(2025, 9, 20).add(const Duration(days: 40)), 0.6),
      ]);
      expect(
        vigorSentence(atual, ant, VigorIndex.ndvi).comparison,
        'No período anterior, nesta mesma época, estava em 0,60 (igual)',
      );
    });
  });
}
