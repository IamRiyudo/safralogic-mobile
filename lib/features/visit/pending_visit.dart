import 'dart:math';

import '../agenda/models.dart';

/// Visita registrada no aparelho e ainda não enviada (toda ou em parte).
///
/// O envio acontece em etapas, e cada etapa fica gravada aqui, para que
/// repetir o envio depois de uma falha nunca crie uma segunda visita:
///   1. cria a visita no servidor e guarda o [serverId];
///   2. envia as fotos uma a uma, contando em [uploadedPhotos].
class PendingVisit {
  PendingVisit({
    required this.localId,
    required this.fieldId,
    required this.title,
    required this.date,
    required this.createdAt,
    String? clientRequestId,
    this.diagnostico,
    this.atividades,
    this.proximasEtapas,
    this.photos = const [],
    this.diagnosticItems = const [],
    this.serverId,
    this.uploadedPhotos = 0,
    this.createAttempted = false,
    this.lastError,
    this.blocked = false,
    this.idConflict = false,
    this.legacyLookupPending = false,
  }) : clientRequestId = clientRequestId ?? newClientRequestId();

  /// Identificador próprio do aparelho (o plano da sprint pede um por registro).
  final String localId;
  final int fieldId;
  final String title;
  final DateTime date;
  final DateTime createdAt;

  /// Chave de idempotência (UUID) enviada ao criar a visita: nasce uma vez, quando
  /// a visita entra na fila, e vai igual em todo reenvio, para o servidor devolver
  /// a visita já criada em vez de duplicar.
  String clientRequestId;
  final String? diagnostico;
  final String? atividades;
  final String? proximasEtapas;

  /// Caminhos das fotos copiadas para a pasta do app.
  final List<String> photos;

  final List<DiagnosticItem> diagnosticItems;

  int? serverId;
  int uploadedPhotos;

  /// Já houve uma tentativa de criar a visita que pode ter chegado ao servidor
  /// sem a resposta voltar (ex.: o sinal caiu no meio).
  bool createAttempted;
  String? lastError;

  /// O servidor recusou de forma definitiva (ex.: foto grande demais): o envio
  /// automático para até a pessoa pedir para tentar de novo ou descartar.
  bool blocked;

  /// O servidor disse que a chave já foi usada em outro talhão ou numa visita
  /// excluída (409). Ao tentar de novo, a chave é trocada.
  bool idConflict;

  /// Visita guardada por uma versão do app sem chave, com criação já tentada:
  /// o servidor pode ter criado sem a resposta chegar, então confere uma vez
  /// antes de criar.
  bool legacyLookupPending;

  bool get created => serverId != null;
  int get photosLeft => photos.length - uploadedPhotos;

  String get statusLabel => blocked
      ? 'Envio parado'
      : !created
      ? 'Aguardando envio'
      : 'Fotos $uploadedPhotos/${photos.length}';

  String get dateParam => date.toIso8601String().substring(0, 10);

  static String newLocalId() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  /// UUID v4 (RFC 4122) com bytes de [Random.secure], sem depender de pacote.
  static String newClientRequestId() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  Map<String, dynamic> toCreateRequest() => {
    'clientRequestId': clientRequestId,
    'title': title,
    'date': dateParam,
    if (_has(diagnostico)) 'diagnostico': diagnostico,
    if (_has(atividades)) 'atividades': atividades,
    if (_has(proximasEtapas)) 'proximasEtapas': proximasEtapas,
    if (diagnosticItems.isNotEmpty)
      'diagnosticItems': [
        for (final d in diagnosticItems) {'name': d.name, 'nivel': d.nivel},
      ],
  };

  static bool _has(String? s) => s != null && s.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'localId': localId,
    'clientRequestId': clientRequestId,
    'fieldId': fieldId,
    'title': title,
    'date': dateParam,
    'createdAt': createdAt.toIso8601String(),
    'diagnostico': diagnostico,
    'atividades': atividades,
    'proximasEtapas': proximasEtapas,
    'photos': photos,
    'diagnosticItems': diagnosticItems.map((d) => d.toJson()).toList(),
    'serverId': serverId,
    'uploadedPhotos': uploadedPhotos,
    'createAttempted': createAttempted,
    'lastError': lastError,
    'blocked': blocked,
    'idConflict': idConflict,
    'legacyLookupPending': legacyLookupPending,
  };

  /// Visita gravada antes da chave existir não tem `clientRequestId`: ganha uma
  /// agora. Se a criação dela já tinha sido tentada, o servidor pode ter criado
  /// a visita sem chave, então [legacyLookupPending] pede a conferência.
  factory PendingVisit.fromJson(Map<String, dynamic> j) => PendingVisit(
    localId: j['localId'] as String,
    clientRequestId: j['clientRequestId'] as String?,
    legacyLookupPending: j['clientRequestId'] == null
        ? (j['createAttempted'] as bool? ?? false) && j['serverId'] == null
        : j['legacyLookupPending'] as bool? ?? false,
    blocked: j['blocked'] as bool? ?? false,
    idConflict: j['idConflict'] as bool? ?? false,
    fieldId: j['fieldId'] as int,
    title: j['title'] as String,
    date: DateTime.parse(j['date'] as String),
    createdAt: DateTime.parse(j['createdAt'] as String),
    diagnostico: j['diagnostico'] as String?,
    atividades: j['atividades'] as String?,
    proximasEtapas: j['proximasEtapas'] as String?,
    photos: List<String>.from(j['photos'] as List? ?? const []),
    diagnosticItems: (j['diagnosticItems'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DiagnosticItem.fromJson)
        .toList(),
    serverId: j['serverId'] as int?,
    uploadedPhotos: j['uploadedPhotos'] as int? ?? 0,
    createAttempted: j['createAttempted'] as bool? ?? false,
    lastError: j['lastError'] as String?,
  );
}
