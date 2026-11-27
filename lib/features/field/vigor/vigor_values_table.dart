import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import 'vigor_models.dart';

/// A tabela com o valor de cada imagem, aberta pelo "Ver os valores".
class VigorValuesTable extends StatefulWidget {
  const VigorValuesTable({super.key, required this.current, required this.previous});

  final VigorPeriod current;
  final VigorPeriod? previous;

  @override
  State<VigorValuesTable> createState() => VigorValuesTableState();
}

class VigorValuesTableState extends State<VigorValuesTable> {
  bool _open = false;

  static const _situation = {
    ImageQuality.clear: 'Sem nuvem',
    ImageQuality.cloudy: 'Nuvem ou sombra',
    ImageQuality.unreliable: 'Dado duvidoso',
  };

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final head = texts.bodySmall?.copyWith(
      color: AppColors.textoSecundario,
      fontWeight: FontWeight.w500,
    );
    final cell = texts.bodyLarge?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final groups = [
      ('Atual', widget.current),
      if (widget.previous != null) ('Anterior', widget.previous!),
    ];
    return Container(
      key: const ValueKey('vigor-values-table'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divisoria),
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.centerLeft,
                child: Text(
                  'Ver os valores em tabela',
                  style: texts.titleMedium,
                ),
              ),
            ),
          ),
          if (_open)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Table(
                    defaultColumnWidth: const IntrinsicColumnWidth(),
                    border: const TableBorder(
                      horizontalInside: BorderSide(color: AppColors.divisoria),
                    ),
                    children: [
                      TableRow(
                        children: [
                          for (final h in const [
                            'Período',
                            'Data',
                            'NDVI',
                            'EVI',
                            'Pixels',
                            'Situação',
                          ])
                            Padding(
                              padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
                              child: Text(h, style: head),
                            ),
                        ],
                      ),
                      for (final (label, period) in groups)
                        for (final o in period.observations)
                          TableRow(
                            children: [
                              for (final t in [
                                label,
                                formatDate(o.date),
                                formatFixed(o.ndvi, 2),
                                formatFixed(o.evi, 2),
                                '${o.pixels}',
                                _situation[o.quality]!,
                              ])
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    6,
                                    12,
                                    6,
                                  ),
                                  child: Text(t, style: cell),
                                ),
                            ],
                          ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
