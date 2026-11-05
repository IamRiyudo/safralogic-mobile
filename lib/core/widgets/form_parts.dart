import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Peças de formulário no mesmo padrão do sistema web: seções numeradas com
/// resumo, rótulo acima do campo e "(opcional)" em cinza.

/// Cabeçalho de seção: número num círculo, título e uma linha explicando.
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.number,
    required this.title,
    required this.description,
    this.optional = false,
  });

  final int number;
  final String title;
  final String description;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: const BoxDecoration(
        color: AppColors.fundo,
        border: Border.symmetric(horizontal: BorderSide(color: AppColors.divisoria)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.cartao,
              border: Border.all(color: AppColors.bordaDeCampo),
            ),
            child: Text('$number', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(description, style: const TextStyle(fontSize: 13, color: AppColors.textoSecundario, height: 1.35)),
              ],
            ),
          ),
          if (optional) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.cartao,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.divisoria),
              ),
              child: const Text('Opcional', style: TextStyle(fontSize: 12, color: AppColors.textoSecundario)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Rótulo acima do campo, com "(opcional)" em cinza quando for o caso.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional = false});

  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          text: text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.texto),
          children: [
            if (optional)
              const TextSpan(
                text: ' (opcional)',
                style: TextStyle(fontWeight: FontWeight.w400, color: AppColors.textoSecundario),
              ),
          ],
        ),
      ),
    );
  }
}

/// Caixa com aparência de campo, para ações que abrem algo (data, busca).
class FieldBox extends StatelessWidget {
  const FieldBox({super.key, required this.text, required this.onTap, this.icon, this.placeholder = false});

  final String text;
  final VoidCallback onTap;
  final IconData? icon;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.bordaDeCampo),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 15,
                    color: placeholder ? AppColors.textoSecundario : AppColors.texto,
                  ),
                ),
              ),
              if (icon != null) Icon(icon, size: 20, color: AppColors.textoSecundario),
            ],
          ),
        ),
      ),
    );
  }
}
