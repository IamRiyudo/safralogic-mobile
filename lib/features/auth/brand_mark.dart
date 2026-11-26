import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/safralogic_symbol.dart';

/// Marca do SafraLogic para fundo escuro (`MarcaSafraLogic sobre="escuro"` do web):
/// o símbolo (o grão com a linha de crescimento) numa placa de verde mais claro que
/// a moldura, e o nome. Desde 16/11/2026 o web usa esta marca; a folha do Lucide saiu.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.compact = false});

  /// Na barra do topo: placa de 32 px e nome em 17/24, como o cabeçalho do web.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tile = compact ? 32.0 : 36.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: tile,
          height: tile,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.molduraSelecionado,
            borderRadius: BorderRadius.circular(AppRadii.button),
          ),
          child: SafraLogicSymbol(size: compact ? 18 : 20, color: AppColors.marcaSobreEscuro),
        ),
        const SizedBox(width: 10),
        Text(
          'SafraLogic',
          style: TextStyle(
            fontFamily: 'Inter',
            color: Colors.white,
            fontSize: compact ? 17 : 20,
            fontWeight: FontWeight.w600,
            height: compact ? 24 / 17 : 28 / 20,
            letterSpacing: compact ? -0.425 : -0.5,
          ),
        ),
      ],
    );
  }
}
