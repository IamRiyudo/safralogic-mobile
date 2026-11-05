import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import 'models.dart';

/// Cor e ícone de cada tipo de operação (`aparencia.ts` do sistema web).
/// A cor é a da categoria e vira só um ponto de 10 px na linha; o ícone é
/// de traço, cinza, e não leva fundo colorido.
extension OperationStyle on OperationType {
  Color get color => switch (this) {
    OperationType.planting => AppColors.opPlanting,
    OperationType.harvesting => AppColors.opHarvesting,
    OperationType.spraying => AppColors.opSpraying,
    OperationType.fertilizing => AppColors.opFertilizing,
    OperationType.liming => AppColors.opLiming,
    OperationType.other => AppColors.opOther,
  };

  IconData get icon => switch (this) {
    OperationType.planting => LucideIcons.sprout,
    OperationType.harvesting => LucideIcons.wheat,
    OperationType.spraying => LucideIcons.sprayCan,
    OperationType.fertilizing => LucideIcons.droplets,
    OperationType.liming => LucideIcons.mountain,
    OperationType.other => LucideIcons.wrench,
  };
}
