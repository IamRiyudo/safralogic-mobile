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

/// Situação do relatório no servidor (`ReportStatus`): o pedido responde 202 em
/// GENERATING e o PDF é montado em segundo plano. Registro sem o campo (guardado
/// antes da mudança) é READY, como o servidor fez com os antigos.
enum ReportStatus {
  generating('GENERATING', 'Gerando'),
  ready('READY', 'Pronto'),
  failed('FAILED', 'Falhou');

  const ReportStatus(this.wire, this.label);

  final String wire;
  final String label;

  static ReportStatus fromWire(Object? value) =>
      values.where((s) => s.wire == value).firstOrNull ?? ReportStatus.ready;
}

/// Por que o PDF não saiu (`ReportFailureCode`), com o texto do web. Só
/// [generationError] não se resolve pedindo de novo: os mesmos dados montariam o
/// mesmo PDF quebrado.
enum ReportFailure {
  generationError('GENERATION_ERROR', 'Os dados do talhão não formaram o PDF.', retry: false),
  storageUnavailable('STORAGE_UNAVAILABLE', 'O arquivo não foi guardado. Peça de novo.'),
  systemBusy('SYSTEM_BUSY', 'O sistema estava ocupado. Peça de novo.'),
  interrupted('INTERRUPTED', 'O servidor reiniciou no meio. Peça de novo.');

  const ReportFailure(this.wire, this.text, {this.retry = true});

  final String wire;
  final String text;
  final bool retry;

  static ReportFailure? fromWire(Object? value) =>
      values.where((f) => f.wire == value).firstOrNull;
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
    this.status = ReportStatus.ready,
    this.failure,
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
  final ReportStatus status;

  /// Só em [ReportStatus.failed].
  final ReportFailure? failure;

  /// Pedido ainda na fila: nasceu no aparelho e ainda não subiu.
  bool get pending => id < 0;

  /// O servidor já recebeu e está montando o PDF.
  bool get generating => !pending && status == ReportStatus.generating;

  /// O PDF existe: só aqui dá para ver, baixar e enviar.
  bool get ready => !pending && status == ReportStatus.ready;

  bool get failed => !pending && status == ReportStatus.failed;

  /// Falhou por um motivo que pedir de novo resolve.
  bool get canRetry => failed && (failure?.retry ?? true);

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
        status: ReportStatus.fromWire(j['status']),
        failure: ReportFailure.fromWire(j['failureCode']),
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
