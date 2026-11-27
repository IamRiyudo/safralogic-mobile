import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// A legenda do gráfico: o que cada marca da linha quer dizer.
enum VigorMark { current, previous, cloudy }

class VigorLegendItem extends StatelessWidget {
  const VigorLegendItem({
    super.key,
    required this.kind,
    required this.text,
    required this.style,
  });

  final VigorMark kind;
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CustomPaint(
        size: Size(kind == VigorMark.cloudy ? 10 : 28, 10),
        painter: VigorMarkPainter(kind),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: Text(text, style: style?.copyWith(height: 18 / 13)),
      ),
    ],
  );
}

class VigorMarkPainter extends CustomPainter {
  VigorMarkPainter(this.kind);

  final VigorMark kind;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = Offset(size.width / 2, size.height / 2);
    switch (kind) {
      case VigorMark.current:
        canvas.drawLine(
          Offset(0, mid.dy),
          Offset(size.width, mid.dy),
          Paint()
            ..color = AppColors.marca
            ..strokeWidth = 2.5,
        );
        canvas.drawCircle(mid, 4, Paint()..color = AppColors.marca);
      case VigorMark.previous:
        final dash = Paint()
          ..color = AppColors.textoSecundario
          ..strokeWidth = 2;
        for (var x = 0.0; x < size.width; x += 10) {
          canvas.drawLine(
            Offset(x, mid.dy),
            Offset((x + 6).clamp(0, size.width), mid.dy),
            dash,
          );
        }
        canvas.drawPath(
          Path()
            ..moveTo(mid.dx, mid.dy - 3.5)
            ..lineTo(mid.dx + 3.5, mid.dy)
            ..lineTo(mid.dx, mid.dy + 3.5)
            ..lineTo(mid.dx - 3.5, mid.dy)
            ..close(),
          Paint()..color = AppColors.textoSecundario,
        );
      case VigorMark.cloudy:
        canvas.drawCircle(mid, 4, Paint()..color = AppColors.cartao);
        canvas.drawCircle(
          mid,
          4,
          Paint()
            ..color = AppColors.texto
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
    }
  }

  @override
  bool shouldRepaint(VigorMarkPainter old) => old.kind != kind;
}

/// Link dentro de uma frase, com alvo de toque de 44 px.
