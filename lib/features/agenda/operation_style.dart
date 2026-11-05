import 'package:flutter/material.dart';

import 'models.dart';

/// Cor e ícone de cada tipo de operação (mesmas cores do sistema web).
extension OperationStyle on OperationType {
  Color get color => switch (this) {
        OperationType.planting => const Color(0xFF059669),
        OperationType.harvesting => const Color(0xFFD97706),
        OperationType.spraying => const Color(0xFF0284C7),
        OperationType.fertilizing => const Color(0xFF7C3AED),
        OperationType.liming => const Color(0xFFE11D48),
        OperationType.other => const Color(0xFF64748B),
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
