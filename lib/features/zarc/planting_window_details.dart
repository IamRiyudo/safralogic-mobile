import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/list_rows.dart';
import 'decendium_ruler.dart';
import '../operations/option_sheet.dart';
import 'planting_window_fields.dart';
import 'planting_window_models.dart';

class PlantingWindowDetails extends StatelessWidget {
  const PlantingWindowDetails({
    super.key,
    required this.window,
    required this.today,
    required this.plantingDate,
    required this.soilCode,
    required this.onSoil,
    required this.crop,
    required this.cycle,
    required this.onCrop,
    required this.onCycle,
  });

  final PlantingWindow window;
  final DateTime today;
  final DateTime? plantingDate;
  final int? soilCode;
  final Future<void> Function(int? code) onSoil;
  final String? crop;
  final int? cycle;
  final ValueChanged<String> onCrop;
  final ValueChanged<int> onCycle;

  @override
  Widget build(BuildContext context) {
    final culture =
        window.crops.where((c) => c.crop == crop).firstOrNull ??
        window.crops.first;
    final current =
        culture.cycles.where((c) => c.code == cycle).firstOrNull ??
        culture.cycles.first;
    final todayDecendium = decendiumOf(today);
    final plantingDecendium = plantingDate == null
        ? null
        : decendiumOf(plantingDate!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (window.crops.length > 1)
          ChoiceField<String>(
            label: 'Cultura',
            title: 'Cultura do ZARC',
            options: [
              for (final c in window.crops)
                SheetOption(value: c.crop, title: c.crop),
            ],
            selected: culture.crop,
            onChanged: onCrop,
          )
        else
          DetailLine(label: 'Cultura', value: culture.crop),
        DetailLine(label: 'Município', value: window.municipalityText),
        SoilSelect(window: window, chosen: soilCode, onChosen: onSoil),
        if (culture.cycles.length > 1)
          ChoiceField<int>(
            label: 'Grupo da cultivar',
            title: 'Grupo da cultivar',
            options: [
              for (final c in culture.cycles)
                SheetOption(value: c.code, title: c.label),
            ],
            selected: current.code,
            onChanged: onCycle,
          )
        else
          DetailLine(label: 'Grupo da cultivar', value: current.label),
        DetailLine(label: 'Manejo', value: managementText(window.management)),
        const SizedBox(height: 12),
        DetailLine(label: 'Hoje', value: describeDecendium(todayDecendium)),
        DetailLine.child(
          label: 'Risco hoje',
          child: RiskText(current.riskAt(todayDecendium)),
        ),
        if (plantingDate != null && plantingDecendium != null) ...[
          DetailLine(
            label: 'Plantio agendado',
            value: formatDate(plantingDate!),
          ),
          DetailLine(
            label: 'Decêndio do plantio',
            value: describeDecendium(plantingDecendium),
          ),
          DetailLine.child(
            label: 'Risco no plantio',
            child: RiskText(current.riskAt(plantingDecendium)),
          ),
        ],
        const SizedBox(height: 20),
        DecendiumRuler(
          risks: current.risks,
          today: todayDecendium,
          planting: plantingDecendium,
        ),
        const SizedBox(height: 20),
        RiskLegend(withPlanting: plantingDecendium != null),
        const SizedBox(height: 20),
        DetailLine(
          label: 'Fonte',
          value:
              '${portariaText(culture.ordinance)}, ${safraText(culture.safra)}. Tábua de Risco do ZARC, Ministério da Agricultura e Pecuária, dados abertos.',
        ),
      ],
    );
  }
}

/// O risco do decêndio, escrito; sem indicação de plantio vem com ícone de alerta e a cor de aviso.
class RiskText extends StatelessWidget {
  const RiskText(this.risk, {super.key});

  final int risk;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    if (risk != 0) return Text(riskSentence(risk), style: style);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            LucideIcons.triangleAlert,
            size: 16,
            color: AppColors.alertaForte,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            riskSentence(risk),
            style: style?.copyWith(color: AppColors.alertaForte),
          ),
        ),
      ],
    );
  }
}
