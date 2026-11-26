import 'package:flutter/material.dart';

import '../../features/auth/brand_mark.dart';
import '../theme/app_colors.dart';
import 'word_fit_text.dart';

/// Marca na barra do topo das abas principais: o símbolo do SafraLogic numa placa
/// e o nome em `text-destaque` (17/24, semibold), como o cabeçalho do sistema web.
class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});

  @override
  Widget build(BuildContext context) => const BrandMark(compact: true);
}

/// Título da tela dentro do conteúdo (`CabecalhoPagina`: `text-titulo`, 28/34).
/// Nenhuma linha embaixo do título (antipadrão 24): nem contagem, nem data, nem
/// resumo do registro. O dado vai para dentro da caixa, em rótulo e valor.
/// [subtitle] só existe para as telas públicas e de acesso (login, recuperar
/// senha), onde quem chega de fora precisa da instrução do que fazer.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WordFitText(title, style: texts.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: texts.bodyLarge?.copyWith(color: AppColors.textoSecundario)),
        ],
      ],
    );
  }
}
