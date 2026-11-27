import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../operations/option_sheet.dart';
import 'planting_window_models.dart';

/// Campo de escolha (não é dado): rótulo em cima e a caixa de 48 px com a largura inteira,
/// texto numa linha só, que abre a folha de opções.
class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.title,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.placeholder = 'Escolha',
    this.note,
  });

  final String label;
  final String title;
  final List<SheetOption<T>> options;
  final T? selected;
  final ValueChanged<T> onChanged;
  final String placeholder;

  /// Texto de apoio embaixo do campo; só quando é verdadeiro para o estado atual.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final current = options.where((o) => o.value == selected).firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
          ),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: '$label: ${current?.title ?? 'escolha'}',
            excludeSemantics: true,
            child: InkWell(
              key: ValueKey('field-$label'),
              borderRadius: BorderRadius.circular(AppRadii.field),
              onTap: () async {
                final picked = await showOptionSheet<T>(
                  context,
                  title: title,
                  options: options,
                  selected: selected,
                );
                if (picked != null) onChanged(picked);
              },
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.cartao,
                  border: Border.all(color: AppColors.bordaDeCampo),
                  borderRadius: BorderRadius.circular(AppRadii.field),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        current?.title ?? placeholder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: texts.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: current == null
                              ? AppColors.textoSecundario
                              : null,
                        ),
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: AppColors.textoSecundario,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 8),
            Text(
              note!,
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Grupo de solo: o do laudo (quando há) e os grupos da tábua. Só consulta.
class SoilSelect extends StatelessWidget {
  const SoilSelect({
    super.key,
    required this.window,
    required this.chosen,
    required this.onChosen,
  });

  static const fromReport = -1;

  final PlantingWindow window;
  final int? chosen;
  final Future<void> Function(int? code) onChosen;

  @override
  Widget build(BuildContext context) {
    final used = window.crops.isEmpty ? null : window.crops.first.soilGroup;
    final hasReport = window.soilSource == 'LAB_REPORT' && used != null;
    final options = <SheetOption<int>>[
      if (hasReport)
        SheetOption(value: fromReport, title: 'Do laudo: ${used.label}'),
      if (chosen != null && window.soilSource == 'INFORMED')
        const SheetOption(value: fromReport, title: 'Voltar ao do laudo'),
      for (final g in window.soilOptions)
        SheetOption(value: g.code, title: g.label),
    ];
    final selected = chosen ?? (hasReport ? fromReport : window.savedSoilCode);
    // O texto de apoio diz só o que é verdade: o que o servidor usou, ou que a escolha vale só nesta consulta.
    final note = selected == null
        ? null
        : chosen != null
        ? 'Escolhido por você, só para esta consulta; não muda o talhão.'
        : window.soilSource == null
        ? null
        : window.soilOriginText;
    return ChoiceField<int>(
      label: 'Grupo de solo',
      title: 'Grupo de solo',
      placeholder: 'Escolha o grupo de solo',
      options: options,
      selected: selected,
      note: note,
      onChanged: (v) => onChosen(v == fromReport ? null : v),
    );
  }
}
