import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import 'word_fit_text.dart';

/// Marca na barra do topo das abas principais: a folha em traço e o nome em
/// `text-destaque` (17/24, semibold), como o cabeçalho do sistema web.
class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.leaf, color: AppColors.marcaSobreEscuro, size: 20),
        const SizedBox(width: 8),
        Text(
          'SafraLogic',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
        ),
      ],
    );
  }
}

/// Título da tela dentro do conteúdo (`CabecalhoPagina`: `text-titulo`, 28/34).
/// [subtitle] é só dado do registro, como a data ou a contagem da lista;
/// nunca frase de apresentação (antipadrão 24).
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
