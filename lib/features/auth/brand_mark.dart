import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Marca do SafraLogic para fundo escuro: o ladrilho com a folha em traço e o
/// nome, como no login do sistema web.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  static const _tile = 40.0;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: _tile,
          height: _tile,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
            // Anel por fora do ladrilho, como o ring-1 do web.
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.2),
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Icon(LucideIcons.leaf, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        const Text(
          'SafraLogic',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            height: 28 / 20,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}
