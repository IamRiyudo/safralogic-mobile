/// Safra (ciclo de cultura) de um talhão, como o backend devolve em `CycleResponse`.
class Cycle {
  const Cycle({
    required this.id,
    required this.fieldId,
    required this.name,
    required this.startDate,
    required this.active,
    this.culture,
    this.endDate,
  });

  final int id;
  final int fieldId;
  final String name;
  final String? culture;
  final DateTime startDate;

  /// Data de encerramento; vazia enquanto a safra está em andamento.
  final DateTime? endDate;
  final bool active;

  factory Cycle.fromJson(Map<String, dynamic> j) => Cycle(
        id: j['id'] as int,
        fieldId: j['fieldId'] as int,
        name: (j['name'] ?? '') as String,
        culture: j['culture'] as String?,
        startDate: DateTime.tryParse('${j['startDate']}') ?? DateTime(1970),
        endDate: j['endDate'] is String ? DateTime.tryParse(j['endDate'] as String) : null,
        active: j['status'] == 'ACTIVE',
      );
}
