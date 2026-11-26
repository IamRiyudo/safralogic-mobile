import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_parts.dart';
import 'review_logic.dart';
import 'review_models.dart';

/// Folha de escolha única, com a atual marcada por ícone e texto. Alvos de 56 px.
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  T? current,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    builder: (sheet) {
      final texts = Theme.of(sheet).textTheme;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Semantics(header: true, child: Text(title, style: texts.titleLarge)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (value, label) in options)
                    InkWell(
                      onTap: () => Navigator.of(sheet).pop(value),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(child: Text(label, style: texts.titleMedium)),
                              if (value == current)
                                const Icon(LucideIcons.check, size: 20, color: AppColors.marca, semanticLabel: 'Selecionado'),
                            ],
                          ),
                        ),
                      ),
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

/// Um teor da camada: o número como o laudo imprime, a unidade do laudo e, logo
/// abaixo, o que ajuda a conferir (o que a IA leu, o valor que entra no cálculo
/// quando a unidade é outra e o aviso de faixa). Mesmo desenho do `CampoDaRevisao`.
class ReviewFieldRow extends StatelessWidget {
  const ReviewFieldRow({
    super.key,
    required this.view,
    required this.controller,
    required this.draft,
    required this.onText,
    required this.onUnit,
    required this.onRestore,
  });

  final ReviewFieldView view;
  final TextEditingController controller;
  final Draft draft;
  final ValueChanged<String> onText;
  final ValueChanged<ReviewUnit> onUnit;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final changed = draftChanged(view, draft);
    final hasError = draftError(draft.text) != null;
    final original = view.original;
    final units = view.field.units;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(view.title),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  key: Key('review-${view.field.code}'),
                  controller: controller,
                  hint: 'Não consta',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
                  validator: draftError,
                  onChanged: onText,
                ),
              ),
              if (units.length > 1) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 132,
                  child: FieldBox(
                    key: Key('review-unit-${view.field.code}'),
                    text: draft.unit?.label ?? units.first.label,
                    icon: LucideIcons.chevronsUpDown,
                    onTap: () async {
                      final picked = await showChoiceSheet<ReviewUnit>(
                        context,
                        title: 'Unidade de ${view.field.label.toLowerCase()} no laudo',
                        options: [for (final u in units) (u, u.label)],
                        current: draft.unit,
                      );
                      if (picked != null) onUnit(picked);
                    },
                  ),
                ),
              ] else if (view.canonicalLabel.isNotEmpty) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(view.canonicalLabel, style: texts.bodyMedium?.copyWith(color: AppColors.textoSecundario)),
                ),
              ],
            ],
          ),
          if (changed && !hasError)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Alterado. Ao salvar, o sistema converte e confere de novo.',
                style: texts.bodySmall?.copyWith(color: AppColors.marca, fontWeight: FontWeight.w500),
              ),
            ),
          if (!changed && original != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text('Corrigido por você.', style: texts.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  Text.rich(
                    TextSpan(
                      text: 'A IA tinha lido ',
                      children: [
                        TextSpan(
                          text: view.describe(original),
                          style: const TextStyle(decoration: TextDecoration.lineThrough),
                        ),
                      ],
                    ),
                    style: grey,
                  ),
                  OutlinedButton.icon(
                    key: Key('review-restore-${view.field.code}'),
                    onPressed: onRestore,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: AppColors.marca),
                    icon: const Icon(LucideIcons.rotateCcw, size: 14),
                    label: const Text('Voltar ao lido'),
                  ),
                ],
              ),
            ),
          if (!changed && view.equivalent != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Entra no cálculo como ${formatReviewNumber(view.equivalent!)} ${view.canonicalLabel}.',
                style: grey,
              ),
            ),
          if (!changed && view.outOfRange != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(LucideIcons.triangleAlert, size: 14, color: AppColors.alertaForte),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      describeOutOfRange(view.outOfRange!),
                      style: texts.bodySmall?.copyWith(color: AppColors.alertaForte),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
