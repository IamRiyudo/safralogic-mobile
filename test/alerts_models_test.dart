import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/alerts/alert_models.dart';

Map<String, dynamic> json({
  int id = 1,
  String type = 'OVERDUE_OPERATION',
  String severity = 'HIGH',
  String? fieldName = 'Talhão 01',
  int? fieldId = 3,
  bool read = false,
  bool resolved = false,
  int? daysLate = 3,
  String? referenceDate = '2026-11-10',
  String message = 'Vento acima de 10 km/h prejudica a pulverização.',
}) => {
  'id': id,
  'type': type,
  'severity': severity,
  'message': message,
  'farmId': 1,
  'farmName': 'Fazenda Boa Vista',
  'fieldId': fieldId,
  'fieldName': fieldName,
  'operationId': 9,
  'referenceDate': referenceDate,
  'daysLate': ?daysLate,
  'read': read,
  'resolved': resolved,
  'readAt': null,
  'resolvedAt': null,
  'createdAt': '2026-11-16T08:00:00',
};

void main() {
  test('lê o alerta do servidor, com campo nulo omitido', () {
    final a = Alert.fromJson(json(daysLate: null));
    expect(a.type, AlertType.overdueOperation);
    expect(a.severity, AlertSeverity.high);
    expect(a.daysLate, isNull);
    expect(a.fieldName, 'Talhão 01');
  });

  test('tipo novo do servidor vira "Alerta" e a lista segue de pé', () {
    final a = Alert.fromJson(json(type: 'ALGO_NOVO'));
    expect(a.type, AlertType.unknown);
    expect(a.type.label, 'Alerta');
    expect(a.type.plural, 'alertas');
  });

  test('rótulos e plurais iguais aos do web', () {
    expect(AlertType.overdueOperation.label, 'Operação atrasada');
    expect(AlertType.weatherRisk.label, 'Risco climático');
    expect(AlertType.soilReportExpired.label, 'Laudo de solo vencido');
    expect(AlertType.zarcPlantingOutOfWindow.label, 'Plantio fora da janela do ZARC');
    expect(AlertType.soilReportExpired.plural, 'laudos de solo vencidos');
    expect(AlertSeverity.high.label, 'Urgente');
    expect(AlertSeverity.medium.label, 'Atenção');
  });

  test('detalhe: atraso, laudo, clima e plantio', () {
    expect(Alert.fromJson(json(daysLate: 1)).detail, '1 dia de atraso, Fazenda Boa Vista');
    expect(Alert.fromJson(json()).detail, '3 dias de atraso, Fazenda Boa Vista');
    expect(
      Alert.fromJson(json(type: 'SOIL_REPORT_EXPIRED', daysLate: null)).detail,
      'Laudo de 10/11/2026, Fazenda Boa Vista',
    );
    expect(
      Alert.fromJson(json(type: 'WEATHER_RISK', daysLate: null)).detail,
      'Vento acima de 10 km/h prejudica a pulverização',
    );
    expect(
      Alert.fromJson(json(type: 'ZARC_PLANTING_OUT_OF_WINDOW', daysLate: null)).detail,
      'Plantio em 10/11/2026, Fazenda Boa Vista',
    );
  });

  test('talhão excluído é dito em palavras e não tem destino', () {
    final a = Alert.fromJson(json(fieldName: null, fieldId: null));
    expect(a.fieldLabel, 'Talhão excluído');
    expect(a.hasDestination, isFalse);
  });

  test('3 ou mais do mesmo tipo viram um grupo, na posição do primeiro', () {
    final list = [
      Alert.fromJson(json(id: 1)),
      Alert.fromJson(json(id: 2, type: 'WEATHER_RISK')),
      Alert.fromJson(json(id: 3)),
      Alert.fromJson(json(id: 4)),
    ];
    final entries = groupAlerts(list);
    expect(entries.length, 2);
    expect(entries[0].group, isNotNull);
    expect(entries[0].group!.length, 3);
    expect(entries[1].single!.id, 2);
  });

  test('resumo do grupo: dois talhões, restantes, não lidos e pior gravidade', () {
    final s = summarizeGroup([
      Alert.fromJson(json(id: 1, fieldName: 'A', severity: 'MEDIUM', read: true)),
      Alert.fromJson(json(id: 2, fieldName: 'B', severity: 'MEDIUM')),
      Alert.fromJson(json(id: 3, fieldName: 'C', severity: 'HIGH')),
    ]);
    expect(s.names, ['A', 'B']);
    expect(s.remaining, 1);
    expect(s.unread, 2);
    expect(s.urgent, isTrue);
  });

  test('texto dos não lidos', () {
    expect(unreadText(0), 'nenhum alerta não lido');
    expect(unreadText(1), '1 alerta não lido');
    expect(unreadText(4), '4 alertas não lidos');
  });
}
