import 'package:flutter/material.dart';

/// O símbolo do SafraLogic (`SimboloSafraLogic` do web, `public/favicon.svg`): um
/// grão com a linha de crescimento dentro, em traço único, desenhado na grade 24x24
/// do web. O mesmo desenho vale para o ícone do app, a abertura, o login e a barra
/// do topo: mudar um é mudar todos.
class SafraLogicSymbol extends StatelessWidget {
  const SafraLogicSymbol({super.key, this.size = 20, this.color = const Color(0xFF6EE7B7)});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(dimension: size, child: CustomPaint(painter: SafraLogicSymbolPainter(color))),
    );
  }
}

class SafraLogicSymbolPainter extends CustomPainter {
  const SafraLogicSymbolPainter(this.color);

  final Color color;

  /// Contorno do grão: `M12 2.8c4.6 2.6 6.6 6.4 6.6 9.7 0 4.3-3 7.7-6.6 8.7-3.6-1-6.6-4.4-6.6-8.7 0-3.3 2-7.1 6.6-9.7Z`.
  static Path grain() => Path()
    ..moveTo(12, 2.8)
    ..relativeCubicTo(4.6, 2.6, 6.6, 6.4, 6.6, 9.7)
    ..relativeCubicTo(0, 4.3, -3, 7.7, -6.6, 8.7)
    ..relativeCubicTo(-3.6, -1, -6.6, -4.4, -6.6, -8.7)
    ..relativeCubicTo(0, -3.3, 2, -7.1, 6.6, -9.7)
    ..close();

  /// A linha que sobe: `m8.4 15 2.4-2.6 2 1.4 2.8-3.6`.
  static Path growth() => Path()
    ..moveTo(8.4, 15)
    ..relativeLineTo(2.4, -2.6)
    ..relativeLineTo(2, 1.4)
    ..relativeLineTo(2.8, -3.6);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    Paint stroke(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = color;
    canvas.drawPath(grain(), stroke(2));
    canvas.drawPath(growth(), stroke(1.75));
    canvas.restore();
  }

  @override
  bool shouldRepaint(SafraLogicSymbolPainter old) => old.color != color;
}
