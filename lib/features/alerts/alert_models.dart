import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';

/// Tipo do alerta, com o texto e o ícone do web (`tipoDeAlerta.ts`). O tipo é
/// sempre dito em palavras; ícone e cor só ajudam.
enum AlertType {
  overdueOperation(
    'OVERDUE_OPERATION',
    'Operação atrasada',
    'operações atrasadas',
    LucideIcons.calendarClock,
  ),
  weatherRisk(
    'WEATHER_RISK',
    'Risco climático',
    'riscos climáticos',
    LucideIcons.cloudRain,
  ),
  soilReportExpired(
    'SOIL_REPORT_EXPIRED',
    'Laudo de solo vencido',
    'laudos de solo vencidos',
    LucideIcons.flaskConical,
  ),
  zarcPlantingOutOfWindow(
    'ZARC_PLANTING_OUT_OF_WINDOW',
    'Plantio fora da janela do ZARC',
    'plantios fora da janela do ZARC',
    LucideIcons.sprout,
  ),

  /// Tipo que o servidor passou a mandar e o app ainda não conhece.
  unknown('', 'Alerta', 'alertas', LucideIcons.bell);

  const AlertType(this.wire, this.label, this.plural, this.icon);

  final String wire;
  final String label;
  final String plural;
  final IconData icon;

  static AlertType of(String? wire) =>
      values.firstWhere((t) => t.wire == wire, orElse: () => unknown);
}

enum AlertSeverity {
  high('Urgente'),
  medium('Atenção');

  const AlertSeverity(this.label);

  final String label;

  static AlertSeverity of(String? wire) => wire == 'HIGH' ? high : medium;
}

/// Um alerta do servidor (`Alerta` do web).
class Alert {
  const Alert({
    required this.id,
    required this.type,
    required this.severity,
    required this.message,
    required this.farmName,
    required this.fieldId,
    required this.fieldName,
    required this.referenceDate,
    required this.daysLate,
    required this.read,
    required this.resolved,
    required this.createdAt,
  });

  factory Alert.fromJson(Map<String, dynamic> json) => Alert(
    id: (json['id'] as num).toInt(),
    type: AlertType.of(json['type'] as String?),
    severity: AlertSeverity.of(json['severity'] as String?),
    message: json['message'] as String? ?? '',
    farmName: json['farmName'] as String?,
    fieldId: (json['fieldId'] as num?)?.toInt(),
    fieldName: json['fieldName'] as String?,
    referenceDate: DateTime.tryParse(json['referenceDate'] as String? ?? ''),
    daysLate: (json['daysLate'] as num?)?.toInt(),
    read: json['read'] as bool? ?? false,
    resolved: json['resolved'] as bool? ?? false,
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
  );

  final int id;
  final AlertType type;
  final AlertSeverity severity;
  final String message;
  final String? farmName;
  final int? fieldId;
  final String? fieldName;
  final DateTime? referenceDate;
  final int? daysLate;
  final bool read;
  final bool resolved;
  final DateTime? createdAt;

  Alert asRead() => Alert(
    id: id,
    type: type,
    severity: severity,
    message: message,
    farmName: farmName,
    fieldId: fieldId,
    fieldName: fieldName,
    referenceDate: referenceDate,
    daysLate: daysLate,
    read: true,
    resolved: resolved,
    createdAt: createdAt,
  );

  /// Sem talhão (excluído) não há para onde ir.
  bool get hasDestination => fieldId != null;

  /// O "onde" da primeira linha: o talhão, ou o aviso de que foi excluído.
  String get fieldLabel => fieldName ?? 'Talhão excluído';

  /// "16/11": o dia em que nasceu, curto para caber ao lado do selo.
  String get shortDay {
    final d = createdAt;
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  /// Segunda linha: o dado que decide, sem repetir o que a primeira já disse.
  String get detail {
    String? text;
    final days = daysLate;
    final ref = referenceDate;
    if (days != null) {
      text = '$days ${days == 1 ? 'dia' : 'dias'} de atraso';
    } else if (type == AlertType.soilReportExpired && ref != null) {
      text = 'Laudo de ${formatDate(ref)}';
    } else if (type == AlertType.weatherRisk) {
      return message.replaceFirst(RegExp(r'\.$'), '');
    } else if (type == AlertType.zarcPlantingOutOfWindow && ref != null) {
      text = 'Plantio em ${formatDate(ref)}';
    } else if (ref != null) {
      text = 'Operação em ${formatDate(ref)}';
    }
    return [
      text,
      farmName,
    ].whereType<String>().where((s) => s.isNotEmpty).join(', ');
  }
}

/// Entrada da lista: um alerta solto ou um grupo do mesmo tipo.
class AlertEntry {
  const AlertEntry.single(Alert this.single) : group = null, type = null;
  const AlertEntry.group(AlertType this.type, List<Alert> this.group)
    : single = null;

  final Alert? single;
  final List<Alert>? group;
  final AlertType? type;
}

/// A partir de quantos do mesmo tipo a lista os junta numa linha só.
const minimumToGroup = 3;

/// O grupo ocupa o lugar do primeiro alerta do tipo, então a ordem do servidor
/// (não lidos primeiro, depois os mais recentes) continua valendo.
List<AlertEntry> groupAlerts(
  List<Alert> alerts, {
  int minimum = minimumToGroup,
}) {
  final byType = <AlertType, List<Alert>>{};
  for (final a in alerts) {
    byType.putIfAbsent(a.type, () => []).add(a);
  }
  final done = <AlertType>{};
  final entries = <AlertEntry>[];
  for (final a in alerts) {
    final same = byType[a.type]!;
    if (same.length < minimum) {
      entries.add(AlertEntry.single(a));
    } else if (done.add(a.type)) {
      entries.add(AlertEntry.group(a.type, same));
    }
  }
  return entries;
}

({List<String> names, int remaining, int unread, bool urgent}) summarizeGroup(
  List<Alert> alerts,
) {
  final names = <String>{...alerts.map((a) => a.fieldLabel)}.toList();
  return (
    names: names.take(2).toList(),
    remaining: names.length > 2 ? names.length - 2 : 0,
    unread: alerts.where((a) => !a.read).length,
    urgent: alerts.any((a) => a.severity == AlertSeverity.high),
  );
}

/// "3 alertas não lidos": o texto que o leitor de tela lê no lugar do número do sino.
String unreadText(int count) {
  if (count == 0) return 'nenhum alerta não lido';
  return count == 1 ? '1 alerta não lido' : '$count alertas não lidos';
}
