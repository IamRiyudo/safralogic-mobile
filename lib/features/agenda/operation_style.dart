import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'models.dart';

/// Cor e ícone de cada tipo de operação (mesmas cores do sistema web).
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
        OperationType.planting => Icons.grass,
        OperationType.harvesting => Icons.agriculture,
        OperationType.spraying => Icons.water_drop_outlined,
        OperationType.fertilizing => Icons.science_outlined,
        OperationType.liming => Icons.landscape_outlined,
        OperationType.other => Icons.more_horiz,
      };
}
