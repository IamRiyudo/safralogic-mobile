import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/surface.dart';

/// Seção numerada de um formulário de cadastro: faixa com número, título e
/// resumo, e o corpo com 20 px nas bordas e entre os campos.
class RegisterSection extends StatelessWidget {
  const RegisterSection({
    super.key,
    required this.number,
    required this.title,
    required this.description,
    required this.children,
    this.optional = false,
  });

  final int number;
  final String title;
  final String description;
  final bool optional;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormSection(
            number: number,
            title: title,
            description: description,
            optional: optional,
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: 20),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Moldura comum dos formulários de cadastro (produtor, fazenda, talhão,
/// localização): seções numeradas, erro do servidor no topo e barra fixa com
/// "Faltam N itens", o botão de salvar e "Cancelar". Quem tem alteração
/// pendente confirma antes de sair.
class RegisterFormLayout extends StatelessWidget {
  const RegisterFormLayout({
    super.key,
    required this.title,
    required this.formKey,
    required this.sections,
    required this.missing,
    required this.purpose,
    required this.saveLabel,
    required this.onSave,
    required this.saving,
    required this.dirty,
    required this.discardWhat,
    this.error,
  });

  final String title;
  final GlobalKey<FormState> formKey;
  final List<Widget> sections;

  /// Itens obrigatórios ainda vazios.
  final int missing;

  /// Complemento de "Tudo pronto para ...", por exemplo "salvar o produtor".
  final String purpose;
  final String saveLabel;
  final VoidCallback onSave;
  final bool saving;

  /// Há algo digitado que se perderia ao sair.
  final bool dirty;

  /// O que se perde, para a pergunta de saída ("o cadastro", "as alterações").
  final String discardWhat;
  final String? error;

  Future<void> _askExit(BuildContext context) async {
    final leave = await showConfirmDialog(
      context,
      title: 'Descartar $discardWhat?',
      message: 'O que você preencheu será perdido.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Continuar editando',
      destructive: true,
    );
    if (leave && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final texts = Theme.of(context).textTheme;
    final status = missing == 0
        ? 'Tudo pronto para $purpose.'
        : missing == 1
            ? 'Falta 1 item para $purpose.'
            : 'Faltam $missing itens para $purpose.';

    return PopScope(
      canPop: saving || !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askExit(context);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Column(
          children: [
            Expanded(
              child: Form(
                key: formKey,
                // Coluna dentro de rolagem (e não ListView): todos os campos ficam
                // montados, então o `validate()` do formulário enxerga os que
                // estão abaixo da dobra.
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (error != null) ...[
                        FormErrorAlert(message: error!),
                        const SizedBox(height: 24),
                      ],
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 24),
                        sections[i],
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Material(
              color: AppColors.cartao,
              shape: const Border(top: BorderSide(color: AppColors.divisoria)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, keyboard ? 8 : 12, 20, keyboard ? 8 : 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          status,
                          style: texts.bodySmall?.copyWith(
                            color: missing == 0 ? AppColors.sucessoForte : AppColors.textoSecundario,
                            fontWeight: missing == 0 ? FontWeight.w500 : FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: saving ? null : onSave,
                        child: saving
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(saveLabel),
                      ),
                      if (!keyboard) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: saving ? null : () => Navigator.of(context).maybePop(),
                          child: const Text('Cancelar'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rótulo acima do campo, com "(opcional)" quando for o caso.
Widget labeled(String label, Widget input, {bool optional = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [FieldLabel(label, optional: optional), input],
    );
