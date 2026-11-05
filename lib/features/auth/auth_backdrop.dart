import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Fundo das telas de entrada sem formulário: a foto da lavoura com os três
/// véus do web. Usado pelo login e pela trava do app.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const Stack(
      fit: StackFit.expand,
      children: [_Photo(), _PhotoVeils()],
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo();

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(_photoFilter),
      child: Image.asset(
        'assets/images/milho.jpg',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// contrast(1.12) saturate(1.2) do web, nessa ordem, em forma de matriz.
const _photoFilter = <double>[
  1.29638, -0.16020, -0.01617, 0, -15.3, //
  -0.04762, 1.18380, -0.01617, 0, -15.3, //
  -0.04762, -0.16020, 1.32783, 0, -15.3, //
  0, 0, 0, 1, 0,
];

/// Os três véus do web: de baixo, da esquerda e o verde no canto.
class _PhotoVeils extends StatelessWidget {
  const _PhotoVeils();

  @override
  Widget build(BuildContext context) {
    const dark = AppColors.fundoAbertura;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                dark.withValues(alpha: 0.95),
                dark.withValues(alpha: 0.45),
                dark.withValues(alpha: 0.25),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                dark.withValues(alpha: 0.85),
                dark.withValues(alpha: 0.3),
                dark.withValues(alpha: 0),
              ],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x00000000), Color(0x00000000), Color(0x1F10B981)],
              stops: [0, 0.5, 1],
            ),
          ),
        ),
      ],
    );
  }
}
