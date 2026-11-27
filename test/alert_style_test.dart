import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/features/alerts/alert_models.dart';
import 'package:safralogic_mobile/features/alerts/alert_style.dart';

void main() {
  test('cada tipo de alerta tem o seu ícone e o tipo novo do servidor cai no sino', () {
    expect(alertIcon(AlertType.overdueOperation), LucideIcons.calendarClock);
    expect(alertIcon(AlertType.weatherRisk), LucideIcons.cloudRain);
    expect(alertIcon(AlertType.soilReportExpired), LucideIcons.flaskConical);
    expect(alertIcon(AlertType.zarcPlantingOutOfWindow), LucideIcons.sprout);
    expect(alertIcon(AlertType.of('TIPO_NOVO')), LucideIcons.bell);
    final icons = {for (final t in AlertType.values) alertIcon(t)};
    expect(icons.length, AlertType.values.length);
  });
}
