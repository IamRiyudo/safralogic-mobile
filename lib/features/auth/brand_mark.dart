import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Nome do sistema com o ícone, para fundo escuro.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.eco, color: AppColors.marcaSobreEscuro, size: 32),
        const SizedBox(width: 10),
        Text(
          'SafraLogic',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}
