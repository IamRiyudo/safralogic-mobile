import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../assistant_models.dart';
import '../sse_parser.dart';

/// Opções de uma pergunta do assistente, numa caixa só, uma por linha e todas
/// da mesma largura: o número (o mesmo que a pessoa pode digitar), o rótulo e o
/// detalhe que diferencia opções de mesmo nome. O toque envia o pedido inteiro
/// ([Choice.value]) como a próxima pergunta (`EscolhasMensagem` do web).
class ChoiceButtons extends StatefulWidget {
  const ChoiceButtons({
    super.key,
    required this.choices,
    required this.state,
    required this.onChoose,
    this.question,
  });

  final List<Choice> choices;
  final ChoicesState state;
  final void Function(String value) onChoose;

  /// A pergunta, que vira o cabeçalho da caixa.
  final Widget? question;

  @override
  State<ChoiceButtons> createState() => _ChoiceButtonsState();
}

class _ChoiceButtonsState extends State<ChoiceButtons> {
  String? _chosen;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final state = widget.state;
    final acceptsTap =
        state == ChoicesState.open || state == ChoicesState.failed;
    // Se o envio falhou, a marca sai e a pessoa escolhe de novo.
    final marked = state == ChoicesState.failed ? null : _chosen;
    final locked = !acceptsTap || marked != null;

    return Semantics(
      container: true,
      label: widget.question == null ? 'Opções de resposta' : null,
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.cartao,
          borderRadius: BorderRadius.circular(AppRadii.button),
          border: Border.all(color: AppColors.divisoria),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.question != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: widget.question,
              ),
              const Divider(height: 1, color: AppColors.divisoria),
            ],
            for (var i = 0; i < widget.choices.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.divisoria),
              _ChoiceRow(
                index: i + 1,
                choice: widget.choices[i],
                chosen: marked == widget.choices[i].value,
                sending: state == ChoicesState.sending,
                locked: locked,
                onTap: () {
                  setState(() => _chosen = widget.choices[i].value);
                  widget.onChoose(widget.choices[i].value);
                },
              ),
            ],
            if (acceptsTap && marked == null) ...[
              const Divider(height: 1, color: AppColors.divisoria),
              Container(
                width: double.infinity,
                color: AppColors.apoio60,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  'Ou responda com o número.',
                  style: texts.bodySmall?.copyWith(
                    color: AppColors.textoSecundario,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.index,
    required this.choice,
    required this.chosen,
    required this.sending,
    required this.locked,
    required this.onTap,
  });

  final int index;
  final Choice choice;
  final bool chosen;
  final bool sending;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final dim = locked && !chosen;
    final spoken = [
      '$index. ${choice.label}',
      ?choice.detail,
      if (chosen) (sending ? 'enviando' : 'escolhido'),
    ].join(', ');
    return Semantics(
      button: true,
      enabled: !locked,
      selected: chosen,
      label: spoken,
      excludeSemantics: true,
      onTap: locked ? null : onTap,
      child: InkWell(
        onTap: locked ? null : onTap,
        child: Container(
          constraints: BoxConstraints(
            minHeight: choice.detail == null ? 44 : 52,
          ),
          color: chosen ? AppColors.marcaClara : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20,
                child: Text(
                  '$index',
                  textAlign: TextAlign.right,
                  style: texts.bodyMedium?.copyWith(
                    color: AppColors.textoSecundario,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      choice.label,
                      style: texts.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: dim
                            ? AppColors.textoSecundario
                            : AppColors.texto,
                      ),
                    ),
                    if (choice.detail != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          choice.detail!,
                          style: texts.bodySmall?.copyWith(
                            color: AppColors.textoSecundario,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 16,
                height: 16,
                child: chosen
                    ? (sending
                          ? const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.marca,
                            )
                          : const Icon(
                              LucideIcons.check,
                              size: 16,
                              color: AppColors.marca,
                            ))
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
