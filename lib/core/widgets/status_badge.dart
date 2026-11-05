import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';

enum BadgeTone { success, warning, danger, neutral }

/// Selo de situação (`Badge` do web): pílula de 12/16 semibold, texto forte
/// sobre o fundo claro do estado, com o estado sempre escrito e, se quiser,
/// um ícone Lucide de 14 px antes do texto. A pílula é permitida só aqui.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, this.tone = BadgeTone.neutral, this.icon});

  final String label;
  final BadgeTone tone;
  final IconData? icon;

  ({Color fg, Color bg}) get _look => switch (tone) {
        BadgeTone.success => (fg: AppColors.sucessoForte, bg: AppColors.sucessoClaro),
        BadgeTone.warning => (fg: AppColors.alertaForte, bg: AppColors.alertaClaro),
        BadgeTone.danger => (fg: AppColors.erroForte, bg: AppColors.erroClaro),
        BadgeTone.neutral => (fg: AppColors.texto, bg: AppColors.apoio),
      };

  @override
  Widget build(BuildContext context) {
    final look = _look;
    final leading = icon;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: look.bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            Icon(leading, size: 14, color: look.fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: look.fg,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
