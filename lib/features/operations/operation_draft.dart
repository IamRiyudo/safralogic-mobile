import '../agenda/models.dart';

/// Valores digitados no formulário de operação, já em tipos do domínio.
/// Sabe montar o corpo da API: cada tipo manda só os campos dele, como no web
/// (`useOperacaoForm.ts`), e o servidor ainda limpa o que não pertence ao tipo.
class OperationDraft {
  const OperationDraft({
    required this.fieldId,
    required this.type,
    required this.date,
    required this.time,
    required this.area,
    this.cycleId,
    this.equipment = '',
    this.operator = '',
    this.productDescription = '',
    this.dosage = '',
    this.cropVariety = '',
    this.estimatedYield,
    this.grainMoisture,
    this.destination = '',
    this.cost,
    this.clearCost = false,
  });

  final int fieldId;
  final int? cycleId;
  final OperationType type;
  final DateTime date;

  /// "HH:mm".
  final String time;
  final double area;
  final String equipment;
  final String operator;
  final String productDescription;
  final String dosage;
  final String cropVariety;
  final double? estimatedYield;
  final double? grainMoisture;
  final String destination;

  /// Custo em R$ (`CampoCusto` do web). Nulo e sem [clearCost] não manda nada: o
  /// servidor mantém o que já tinha.
  final double? cost;

  /// Campo apagado numa operação que já tinha custo: manda `cost: null`, que limpa
  /// (`custoParaEnviar` do web).
  final bool clearCost;

  bool get isHarvest => type == OperationType.harvesting;

  static String dateParam(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// O backend recusa horário sem os segundos.
  static String timeParam(String hhmm) => hhmm.length == 5 ? '$hhmm:00' : hhmm;

  Map<String, dynamic> toBody() {
    String? text(String v) => v.trim().isEmpty ? null : v.trim();
    return {
      'fieldId': fieldId,
      'cycleId': ?cycleId,
      'type': type.code,
      'date': dateParam(date),
      'time': timeParam(time),
      'area': area,
      'equipment': ?text(equipment),
      'operator': ?text(operator),
      if (clearCost) 'cost': null else 'cost': ?cost,
      if (isHarvest) ...{
        'cropVariety': ?text(cropVariety),
        'estimatedYield': ?estimatedYield,
        'grainMoisture': ?grainMoisture,
        'destination': ?text(destination),
      } else ...{
        'productDescription': ?text(productDescription),
        'dosage': ?text(dosage),
      },
    };
  }
}
