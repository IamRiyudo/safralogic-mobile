import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import 'vigor_models.dart';
import 'vigor_summary.dart';

const _height = 260.0;
const _marginTop = 12.0;
const _marginRight = 14.0;
const _marginBottom = 36.0;
const _marginLeft = 40.0;

/// Linha do tempo do índice, de 0 a 1, em dias desde o início de cada safra (as duas
/// começam no mesmo ponto, para a comparação ser época contra época). Desenhada à
/// mão, como o gráfico do web: são duas linhas e os marcadores.
///
/// Nada depende só da cor: a safra atual é linha cheia com círculo cheio; a
/// anterior, linha tracejada com losango pequeno; imagem com nuvem ou sombra é
/// círculo vazio, fora da linha. A tabela com os mesmos valores fica na aba.
class VigorChart extends StatelessWidget {
  const VigorChart({
    super.key,
    required this.current,
    required this.previous,
    required this.index,
    required this.title,
    required this.summary,
  });

  final VigorPeriod current;
  final VigorPeriod? previous;
  final VigorIndex index;

  /// A frase que o gráfico responde: vira o título para o leitor de tela.
  final String title;

  /// Resumo em texto, para o leitor de tela.
  final String summary;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$title. $summary',
      image: true,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, c) {
            final width = math.max(260.0, c.maxWidth);
            return CustomPaint(
              size: Size(width, _height),
              painter: VigorChartPainter(
                current: current,
                previous: previous,
                index: index,
                labelStyle: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: AppColors.textoSecundario,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class VigorChartPainter extends CustomPainter {
  VigorChartPainter({
    required this.current,
    required this.previous,
    required this.index,
    required this.labelStyle,
  });

  final VigorPeriod current;
  final VigorPeriod? previous;
  final VigorIndex index;

  /// A fonte do app (a do tema), para o texto do gráfico não cair na padrão do sistema.
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final areaWidth = size.width - _marginLeft - _marginRight;
    final areaHeight = _height - _marginTop - _marginBottom;

    final currentDays = [
      for (final o in current.observations) daysSince(current.start, o.date),
    ];
    final previousDays = previous == null
        ? <int>[]
        : [
            for (final o in previous!.observations)
              daysSince(previous!.start, o.date),
          ];
    final maxDays = math.max(
      30,
      [...currentDays, ...previousDays].fold<int>(0, math.max),
    );
    final step = maxDays > 180 || size.width < 480 ? 60 : 30;

    double x(int days) => _marginLeft + (days / maxDays) * areaWidth;
    // Valor negativo (água, sombra) fica colado no zero; o valor exato está na tabela.
    double y(double value) => _marginTop + (1 - value.clamp(0, 1)) * areaHeight;

    final grid = Paint()..color = AppColors.divisoria;
    for (final mark in const [0.0, 0.25, 0.5, 0.75, 1.0]) {
      grid.strokeWidth = mark == 0 ? 1.5 : 1;
      canvas.drawLine(
        Offset(_marginLeft, y(mark)),
        Offset(size.width - _marginRight, y(mark)),
        grid,
      );
      final text = _label(formatNumber(mark));
      text.paint(
        canvas,
        Offset(_marginLeft - 8 - text.width, y(mark) - text.height / 2),
      );
    }

    for (var d = 0; d <= maxDays; d += step) {
      final text = _label(d == 0 ? 'Início' : '$d d');
      final left = d == 0
          ? x(d)
          : (x(d) > size.width - _marginRight - 18
                ? x(d) - text.width
                : x(d) - text.width / 2);
      text.paint(canvas, Offset(left, _height - 14 - text.height / 2));
    }

    if (previous != null) {
      final clear = clearImages(previous!);
      _dashed(
        canvas,
        _line(clear, previous!.start, x, y),
        Paint()
          ..color = AppColors.textoSecundario
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
      final diamond = Paint()..color = AppColors.textoSecundario;
      for (final o in clear) {
        final cx = x(daysSince(previous!.start, o.date));
        final cy = y(o.value(index));
        canvas.drawPath(
          Path()
            ..moveTo(cx, cy - 3.5)
            ..lineTo(cx + 3.5, cy)
            ..lineTo(cx, cy + 3.5)
            ..lineTo(cx - 3.5, cy)
            ..close(),
          diamond,
        );
      }
    }

    canvas.drawPath(
      _line(clearImages(current), current.start, x, y),
      Paint()
        ..color = AppColors.marca
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    for (final o in current.observations) {
      final center = Offset(
        x(daysSince(current.start, o.date)),
        y(o.value(index)),
      );
      if (o.quality == ImageQuality.clear) {
        canvas.drawCircle(center, 4, Paint()..color = AppColors.marca);
      } else {
        canvas.drawCircle(center, 4, Paint()..color = AppColors.cartao);
        canvas.drawCircle(
          center,
          4,
          Paint()
            ..color = AppColors.texto
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  Path _line(
    List<VigorImage> images,
    DateTime start,
    double Function(int) x,
    double Function(double) y,
  ) {
    final path = Path();
    for (var i = 0; i < images.length; i++) {
      final point = Offset(
        x(daysSince(start, images[i].date)),
        y(images[i].value(index)),
      );
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  void _dashed(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, math.min(distance + 6, metric.length)),
          paint,
        );
        distance += 10;
      }
    }
  }

  TextPainter _label(String text) => TextPainter(
    text: TextSpan(text: text, style: labelStyle),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  bool shouldRepaint(VigorChartPainter old) =>
      old.current != current ||
      old.previous != previous ||
      old.index != index ||
      old.labelStyle != labelStyle;
}
