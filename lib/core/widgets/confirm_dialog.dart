import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Pergunta antes de uma ação sem volta ou que muda o estado (`ConfirmacaoExclusao`
/// do web): raio 20, `p-5`, título 17/24, botões de 48 px empilhados, o de
/// confirmar em cima e "Cancelar" embaixo. [destructive] pinta a confirmação de
/// vermelho (excluir, descartar). Devolve `true` só se a pessoa confirmou;
/// tocar fora ou em Cancelar devolve `false`.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return confirmed ?? false;
}

class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancelar',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(title, style: texts.titleLarge)),
            const SizedBox(height: 4),
            Text(message, style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: destructive ? FilledButton.styleFrom(backgroundColor: AppColors.erro) : null,
              child: Text(confirmLabel),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(cancelLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Guarda de saída de um formulário: com algo preenchido ([dirty]), voltar
/// pergunta "Descartar [what]?" antes de perder o que foi digitado. "Continuar
/// editando" fica na tela; "Descartar" sai. Sem alteração, sai direto.
class DiscardGuard extends StatelessWidget {
  const DiscardGuard({
    super.key,
    required this.dirty,
    required this.what,
    required this.child,
    this.message = 'O que você preencheu será perdido.',
  });

  final bool dirty;

  /// O que se perde, com artigo: "o item", "as alterações".
  final String what;
  final String message;
  final Widget child;

  Future<void> _ask(BuildContext context) async {
    final leave = await showConfirmDialog(
      context,
      title: 'Descartar $what?',
      message: message,
      confirmLabel: 'Descartar',
      cancelLabel: 'Continuar editando',
      destructive: true,
    );
    if (leave && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _ask(context);
      },
      child: child,
    );
  }
}
