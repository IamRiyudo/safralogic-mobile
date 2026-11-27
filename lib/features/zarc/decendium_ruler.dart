import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import 'planting_window_models.dart';

const _monthLabels = [
  'Jan',
  'Fev',
  'Mar',
  'Abr',
  'Mai',
  'Jun',
  'Jul',
  'Ago',
  'Set',
  'Out',
  'Nov',
  'Dez',
];

/// Cores de cada risco (tokens de estado); o risco vai sempre escrito dentro.
({Color bg, Color fg}) riskColors(int risk) => switch (risk) {
  20 => (bg: AppColors.sucessoClaro, fg: AppColors.sucessoForte),
  30 => (bg: AppColors.alertaClaro, fg: AppColors.alertaForte),
  40 => (bg: AppColors.erroClaro, fg: AppColors.erroForte),
  _ => (bg: const Color(0xFFF8F9F8), fg: AppColors.textoSecundario),
};

/// A régua dos 36 decêndios (`ReguaDeDecendios` do web): um quadrado por
/// decêndio, agrupados por mês, com o risco escrito (20, 30 ou 40) e a cor só
/// como reforço. Mês sem número é mês sem indicação de plantio (traço). Duas
/// colunas de meses no celular (três a partir de 480 px), então nunca rola de lado.
class DecendiumRuler extends StatelessWidget {
  const DecendiumRuler({
    super.key,
    required this.risks,
    required this.today,
    this.planting,
    this.plantingLabel = 'plantio agendado',
  });

  /// 36 riscos, o primeiro decêndio primeiro.
  final List<int> risks;

  /// Decêndio de hoje (1 a 36).
  final int today;

  /// Decêndio do plantio agendado, se houver.
  final int? planting;
  final String plantingLabel;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 480 ? 3 : 2;
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Semantics(
          label: 'Risco de perda do plantio em cada decêndio do ano',
          child: Wrap(
            spacing: gap,
            runSpacing: 16,
            children: [
              for (var m = 0; m < 12; m++)
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          _monthLabels[m],
                          style: texts.bodySmall?.copyWith(
                            color: AppColors.textoSecundario,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var part = 0; part < 3; part++) ...[
                            if (part > 0) const SizedBox(width: 4),
                            Expanded(
                              child: _Cell(
                                decendium: m * 3 + part + 1,
                                ruler: this,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.decendium, required this.ruler});

  final int decendium;
  final DecendiumRuler ruler;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final risk = ruler.risks[decendium - 1];
    final isToday = decendium == ruler.today;
    final isPlanting = decendium == ruler.planting;
    final colors = riskColors(risk);
    final label = [
      '${describeDecendium(decendium)}: ${riskText(risk)}',
      if (isToday) 'hoje',
      if (isPlanting) ruler.plantingLabel,
    ].join(', ');
    return Column(
      children: [
        Semantics(
          label: label,
          image: true,
          excludeSemantics: true,
          child: CustomPaint(
            foregroundPainter: risk == 0 ? const _DashedBorder() : null,
            child: Container(
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.bg,
                borderRadius: BorderRadius.circular(AppRadii.button),
              ),
              child: Text(
                risk == 0 ? '–' : '$risk',
                style: texts.bodySmall?.copyWith(
                  color: colors.fg,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: SizedBox(
            height: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isToday)
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.texto,
                      shape: BoxShape.circle,
                    ),
                  ),
                if (isToday && isPlanting) const SizedBox(width: 4),
                if (isPlanting)
                  Transform.rotate(
                    angle: 0.785398,
                    child: Container(
                      width: 8,
                      height: 8,
                      color: AppColors.marca,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Borda tracejada do "sem indicação de plantio" (`border-dashed` do web).
class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.divisoria
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadii.button),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 3), paint);
        d += 6;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => false;
}

/// Legenda da régua: o risco em texto, hoje e o plantio agendado.
class RiskLegend extends StatelessWidget {
  const RiskLegend({super.key, required this.withPlanting});

  final bool withPlanting;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textoSecundario);
    Widget item(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 8),
        Text(text, style: style),
      ],
    );
    Widget swatch(int risk) {
      final c = riskColors(risk);
      return Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: BorderRadius.circular(6),
          border: risk == 0 ? Border.all(color: AppColors.divisoria) : null,
        ),
      );
    }

    return Semantics(
      label: 'Legenda',
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        children: [
          item(swatch(20), 'Risco de perda de 20%'),
          item(swatch(30), 'Risco de perda de 30%'),
          item(swatch(40), 'Risco de perda de 40%'),
          item(swatch(0), 'Sem indicação de plantio'),
          item(
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.texto,
                shape: BoxShape.circle,
              ),
            ),
            'Hoje',
          ),
          if (withPlanting)
            item(
              Transform.rotate(
                angle: 0.785398,
                child: Container(width: 8, height: 8, color: AppColors.marca),
              ),
              'Plantio agendado',
            ),
        ],
      ),
    );
  }
}
