import '../../features/visit/pending_visit.dart';

/// Tipos de envio da fila antiga em JSON (`fila_envios`). Só a migração lê.
abstract final class SyncKinds {
  static const createOperation = 'operation.create';
  static const finalizeVisit = 'visit.finalize';
}

/// Um pedido da fila antiga em JSON (`fila_envios.json`), guardado no aparelho até
/// subir. O app não grava mais nele: a fila agora é a do banco. Esta classe fica só
/// para a migração (`JsonQueueMigration`) ler o que uma versão anterior deixou.
///
/// O pedido é gravado inteiro (método, caminho, corpo) e a chave de
/// idempotência nasce uma vez, na criação: todo reenvio é o mesmo pedido, então
/// o servidor devolve o que já criou em vez de duplicar.
class SyncJob {
  SyncJob({
    required this.localId,
    required this.kind,
    required this.method,
    required this.path,
    required this.title,
    required this.createdAt,
    this.subtitle,
    this.body,
    this.clientRequestId,
    this.targetId,
    this.lastError,
    this.blocked = false,
    this.keyConflict = false,
  });

  final String localId;
  final String kind;
  final String method;
  final String path;

  /// O que a lista "Aguardando envio" escreve (guardado para sobreviver ao app fechado).
  final String title;
  final String? subtitle;
  final DateTime createdAt;

  /// Corpo sem a chave; a chave entra como `clientRequestId` na hora de enviar.
  final Map<String, dynamic>? body;

  /// Chave de idempotência. Nula quando o próprio endpoint já é idempotente
  /// (como `PUT /visits/{id}/finalize`).
  String? clientRequestId;

  /// Registro a que o pedido se refere (ex.: id da visita), para a tela dele saber.
  final int? targetId;

  String? lastError;

  /// O servidor recusou de forma definitiva: o envio automático para até a
  /// pessoa pedir para tentar de novo ou descartar.
  bool blocked;

  /// Recusa 409: a chave já foi usada por outro registro. Ao tentar de novo, troca.
  bool keyConflict;

  String get statusLabel => blocked ? 'Envio parado' : 'Aguardando envio';

  Map<String, dynamic>? get requestBody => body == null && clientRequestId == null
      ? null
      : {...?body, 'clientRequestId': ?clientRequestId};

  static String newLocalId() => PendingVisit.newLocalId();
  static String newClientRequestId() => PendingVisit.newClientRequestId();

  Map<String, dynamic> toJson() => {
    'localId': localId,
    'kind': kind,
    'method': method,
    'path': path,
    'title': title,
    'subtitle': subtitle,
    'createdAt': createdAt.toIso8601String(),
    'body': body,
    'clientRequestId': clientRequestId,
    'targetId': targetId,
    'lastError': lastError,
    'blocked': blocked,
    'keyConflict': keyConflict,
  };

  factory SyncJob.fromJson(Map<String, dynamic> j) => SyncJob(
    localId: j['localId'] as String,
    kind: j['kind'] as String,
    method: j['method'] as String,
    path: j['path'] as String,
    title: j['title'] as String,
    subtitle: j['subtitle'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String),
    body: (j['body'] as Map?)?.cast<String, dynamic>(),
    clientRequestId: j['clientRequestId'] as String?,
    targetId: j['targetId'] as int?,
    lastError: j['lastError'] as String?,
    blocked: j['blocked'] as bool? ?? false,
    keyConflict: j['keyConflict'] as bool? ?? false,
  );
}
