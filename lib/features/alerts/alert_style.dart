import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'alert_models.dart';

/// O ícone de cada tipo de alerta: desenho é da tela, o modelo só diz o tipo.
IconData alertIcon(AlertType type) => switch (type) {
  AlertType.overdueOperation => LucideIcons.calendarClock,
  AlertType.weatherRisk => LucideIcons.cloudRain,
  AlertType.soilReportExpired => LucideIcons.flaskConical,
  AlertType.zarcPlantingOutOfWindow => LucideIcons.sprout,
  AlertType.unknown => LucideIcons.bell,
};
