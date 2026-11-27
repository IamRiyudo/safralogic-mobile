import '../../../core/format.dart';
import 'vigor_models.dart';

/// Mais perto que isso (em dias) é "a mesma época" na safra anterior; o satélite
/// passa a cada ~5 dias.
const _toleranceDays = 8;

/// Variação menor que isso é ruído de uma imagem para outra, não tendência.
const _stableLimit = 0.05;

const _fewImages =
    'Poucas imagens sem nuvem para dizer se o vigor subiu ou caiu';

/// Uma observação por data, preferindo a sem nuvem: duas passagens no mesmo dia
/// desenhariam dois pontos na mesma coluna e contariam a mesma data duas vezes.
VigorPeriod oneImagePerDate(VigorPeriod period) {
  final byDate = <DateTime, VigorImage>{};
  for (final o in period.observations) {
    final existing = byDate[o.date];
    if (existing == null ||
        (existing.quality != ImageQuality.clear &&
            o.quality == ImageQuality.clear)) {
      byDate[o.date] = o;
    }
  }
  final sorted = byDate.values.toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  return period.copyWith(observations: sorted);
}

/// Só a imagem sem nuvem mede a lavoura; a com nuvem mede a nuvem.
List<VigorImage> clearImages(VigorPeriod period) => [
  for (final o in period.observations)
    if (o.quality == ImageQuality.clear) o,
];

/// Dias entre duas datas (em UTC, para o horário de verão não contar).
int daysSince(DateTime start, DateTime date) => date.difference(start).inDays;

class VigorSentence {
  const VigorSentence({required this.title, this.comparison});

  /// O que o gráfico responde: o vigor subiu, caiu ou está estável.
  final String title;

  /// Contra a safra anterior na mesma época; nulo sem imagem comparável.
  final String? comparison;
}

String _n(double v) => formatFixed(v, 2);

double _mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;

/// A pergunta que o gráfico responde ("a lavoura caiu?"): compara a média das
/// últimas imagens sem nuvem com a das anteriores (2 contra 2 quando há 4, senão 1
/// contra 1) e, à parte, o último valor com a safra anterior na mesma época.
VigorSentence vigorSentence(
  VigorPeriod current,
  VigorPeriod? previous,
  VigorIndex index,
) {
  final clear = clearImages(current);
  if (clear.length < 2) return const VigorSentence(title: _fewImages);

  final n = clear.length >= 4 ? 2 : 1;
  final recent = [
    for (final o in clear.sublist(clear.length - n)) o.value(index),
  ];
  final before = [
    for (final o in clear.sublist(clear.length - 2 * n, clear.length - n))
      o.value(index),
  ];
  final after = _mean(recent);
  final prior = _mean(before);
  final change = prior == 0 ? 0.0 : (after - prior) / prior;
  final where = n == 2 ? 'nas últimas 2 imagens' : 'na última imagem';

  final String title;
  if (change.abs() < _stableLimit) {
    title = 'Vigor estável $where, em ${_n(after)}';
  } else {
    final word = change < 0 ? 'Queda' : 'Alta';
    title =
        '$word de ${(change.abs() * 100).round()}% $where, de ${_n(prior)} para ${_n(after)}';
  }
  return VigorSentence(
    title: title,
    comparison: _compare(clear.last, current, previous, index),
  );
}

String? _compare(
  VigorImage last,
  VigorPeriod current,
  VigorPeriod? previous,
  VigorIndex index,
) {
  if (previous == null) return null;
  final day = daysSince(current.start, last.date);
  final candidates =
      [
          for (final o in clearImages(previous))
            (o: o, distance: (daysSince(previous.start, o.date) - day).abs()),
        ].where((c) => c.distance <= _toleranceDays).toList()
        ..sort((a, b) => a.distance.compareTo(b.distance));
  if (candidates.isEmpty) return null;

  final before = candidates.first.o.value(index);
  final now = last.value(index);
  final base =
      'No período anterior, nesta mesma época, estava em ${_n(before)}';
  if (before == 0) return base;
  final diff = (((now - before) / before) * 100).round();
  if (diff == 0) return '$base (igual)';
  return '$base (${diff.abs()}% ${diff < 0 ? 'abaixo' : 'acima'})';
}
