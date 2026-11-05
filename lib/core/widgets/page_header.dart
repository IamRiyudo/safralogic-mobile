import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Marca na barra do topo das abas principais, como no sistema web.
class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.eco, color: AppColors.marcaSobreEscuro, size: 24),
        SizedBox(width: 8),
        Text('SafraLogic', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: Colors.white)),
      ],
    );
  }
}

/// Título da tela dentro do conteúdo (a aba em que o agrônomo está).
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: const TextStyle(color: AppColors.textoSecundario)),
        ],
      ],
    );
  }
}
