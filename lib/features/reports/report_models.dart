/// Tipo de relatório, com o valor que a API usa e o rótulo do web
/// (`ROTULO_TIPO_RELATORIO`).
enum ReportType {
  visit('visit', 'Relatório de Visita Técnica'),
  management('management', 'Relatório de Manejo'),
  fullSeason('full-season', 'Relatório de Safra Completa');

  const ReportType(this.wire, this.label);

  final String wire;
  final String label;

  static ReportType fromWire(Object? value) =>
      values.where((t) => t.wire == value).firstOrNull ?? ReportType.visit;
}

/// Relatório gerado: só o metadado. O PDF vem de `GET /reports/{id}/pdf`.
class Report {
  const Report({
    required this.id,
    required this.farmId,
    required this.fieldId,
    required this.type,
    required this.fileName,
    required this.createdAt,
    this.cycleId,
    this.observation,
    this.useAi = false,
    this.generatedByName,
  });

  final int id;
  final int farmId;
  final int fieldId;
  final int? cycleId;
  final ReportType type;
  final String? observation;
  final bool useAi;
  final String fileName;
  final String? generatedByName;
  final DateTime createdAt;

  /// Pedido ainda na fila: nasceu no aparelho e o servidor não gerou o PDF.
  bool get pending => id < 0;

  factory Report.fromJson(Map<String, dynamic> j) => Report(
        id: (j['id'] as num).toInt(),
        farmId: (j['farmId'] as num).toInt(),
        fieldId: (j['fieldId'] as num).toInt(),
        cycleId: (j['cycleId'] as num?)?.toInt(),
        type: ReportType.fromWire(j['type']),
        observation: j['observation'] as String?,
        useAi: (j['useAi'] as bool?) ?? false,
        fileName: (j['fileName'] ?? 'relatorio.pdf') as String,
        generatedByName: j['generatedByName'] as String?,
        createdAt: DateTime.tryParse('${j['createdAt']}') ?? DateTime(1970),
      );
}

/// Safra (ciclo) de um talhão, só o que o relatório precisa.
class CycleInfo {
  const CycleInfo({required this.id, required this.name, required this.active});

  final int id;
  final String name;
  final bool active;

  factory CycleInfo.fromJson(Map<String, dynamic> j) => CycleInfo(
        id: (j['id'] as num).toInt(),
        name: (j['name'] ?? 'Safra') as String,
        active: j['status'] == 'ACTIVE',
      );
}

/// Contato do produtor dono da fazenda, para sugerir a mensagem do envio.
class ProducerContact {
  const ProducerContact({required this.name, this.whatsapp, this.email});

  final String name;
  final String? whatsapp;
  final String? email;

  factory ProducerContact.fromJson(Map<String, dynamic> j) => ProducerContact(
        name: (j['name'] ?? '') as String,
        whatsapp: j['whatsapp'] as String?,
        email: j['email'] as String?,
      );
}
