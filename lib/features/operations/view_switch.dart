import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';

/// Alternador "Agenda" e "Mês" do Agendamento (as abas do web). Dois botões de
/// 44 px num quadro único; o escolhido leva fundo, negrito e um "visto", então
/// a cor não é a única pista. Não usa o SegmentedButton do Material, que é pílula.
class ViewSwitch extends StatelessWidget {
  const ViewSwitch({super.key, required this.monthSelected, required this.onChanged});

  final bool monthSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.button);
    return Semantics(
      container: true,
      label: 'Visão do agendamento',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.apoio,
          borderRadius: BorderRadius.circular(AppRadii.field),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              _Option(label: 'Agenda', icon: LucideIcons.listTodo, on: !monthSelected, radius: radius, onTap: () => onChanged(false)),
              const SizedBox(width: 4),
              _Option(label: 'Mês', icon: LucideIcons.calendarDays, on: monthSelected, radius: radius, onTap: () => onChanged(true)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.label, required this.icon, required this.on, required this.radius, required this.onTap});

  final String label;
  final IconData icon;
  final bool on;
  final BorderRadius radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? AppColors.cartao : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(on ? LucideIcons.check : icon, size: 16, color: on ? AppColors.marca : AppColors.textoSecundario),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? AppColors.texto : AppColors.textoSecundario,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
