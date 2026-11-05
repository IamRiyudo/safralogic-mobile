import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../storage/account_session.dart';
import 'conflict_resolver.dart';
import 'engine/record_store.dart';
import 'engine/sync_coordinator.dart';
import 'sent_notices.dart';

/// Um envio que espera na fila do banco, pronto para a lista "Aguardando envio".
///
/// Todos os pedidos de um mesmo registro viram uma linha só: a visita nova leva
/// as fotos dela junto.
class PendingItem {
  const PendingItem({
    required this.localId,
    required this.entity,
    required this.kind,
    required this.seqs,
    required this.data,
    required this.state,
    this.ids = const [],
    this.photoCount = 0,
    this.attempts = 0,
    this.error,
    this.dependsOn = const {},
    this.createdAt,
    this.conflict,
  });

  final String localId;
  final String entity;

  /// O que o pedido faz com o registro (`create`, `update`, `delete`, `photo` ou
  /// o nome de uma ação, como `finalize`).
  final String kind;

  /// Pedidos da fila que esta linha reúne.
  final List<int> seqs;

  /// O registro como as telas o veem.
  final Map<String, dynamic> data;

  /// Os ids que as telas podem ter para o registro: o do servidor e o temporário,
  /// que segue valendo depois de o servidor confirmar.
  final List<int> ids;

  /// Fotos que sobem junto (ou sozinhas, quando a visita já existe no servidor).
  final int photoCount;

  final String state;
  final int attempts;
  final String? error;

  /// Registros de outras linhas que precisam subir antes desta.
  final Set<String> dependsOn;

  /// Quando a pessoa fez o registro (o primeiro pedido da linha).
  final DateTime? createdAt;

  /// Os dois lados, quando o servidor mudou o registro antes do envio.
  final ConflictData? conflict;

  bool get isConflict => state == OutboxStates.conflict;

  bool get stopped => state != OutboxStates.pending;

  /// Visita nova, ou visita só com fotos a enviar.
  bool get isVisitUpload =>
      entity == 'visits' &&
      (kind == OutboxKinds.create || kind == OutboxKinds.photo);

  String get statusLabel => stopped ? 'Envio parado' : 'Aguardando envio';
}

/// A fila do banco como as telas a enxergam: o que espera para subir, o que
/// parou por recusa, e o aviso "Enviado ao servidor" quando algo que esperou sobe.
///
/// Só mostra o que de fato espera: o envio que o motor faz na hora, com sinal,
/// não pisca na lista nem vira aviso.
class PendingSends extends ChangeNotifier implements AccountBound {
  PendingSends({
    required Future<AppDatabase> Function() this._database,
    this._coordinator,
  }) : conflicts = ConflictResolver(
         _database,
         onResolved: () => unawaited(_coordinator?.sync()),
       );

  /// Sem banco: o que as telas recebem quando um teste não exercita a fila.
  PendingSends.none()
    : _database = null,
      _coordinator = null,
      conflicts = ConflictResolver(_noDatabase);

  static Future<AppDatabase> _noDatabase() => throw StateError('Fila sem banco.');

  final Future<AppDatabase> Function()? _database;
  final SyncCoordinator? _coordinator;

  /// Resolve os conflitos que a pessoa decidiu na tela "Conflito".
  final ConflictResolver conflicts;

  /// Envios feitos sem a pessoa esperar, para o aviso "Enviado ao servidor".
  final notices = SentNotices();

  StreamSubscription<List<PendingItem>>? _watch;
  List<PendingItem> _all = const [];
  List<PendingItem> _shown = const [];
  final Map<String, _Tracked> _tracked = {};
  final Set<int> _discarded = {};
  int _session = 0;

  /// Linhas à espera de envio ou paradas por recusa que a tela deve mostrar.
  List<PendingItem> get items => _shown;

  /// Tudo o que ainda não subiu, inclusive o que o motor está para enviar.
  List<PendingItem> get all => _all;

  bool get isEmpty => _shown.isEmpty;

  /// Linhas que só podem subir depois de [item], na ordem da fila, netos inclusive.
  List<PendingItem> dependentsOf(PendingItem item) => _dependentsIn(item, _all);

  static List<PendingItem> _dependentsIn(PendingItem item, List<PendingItem> items) => [
    for (final other in _behind({_lineOf(item)}, items))
      if (_lineOf(other) != _lineOf(item)) other,
  ];

  /// Cada linha da lista é identificada pelo primeiro pedido dela: o registro pode
  /// ter várias linhas, e uma não é a outra.
  static int _lineOf(PendingItem item) => item.seqs.first;

  /// Pedidos de um registro que ainda esperam, pelo id das telas.
  List<PendingItem> of(String entity, int id) => [
    for (final item in _all)
      if (item.entity == entity && item.ids.contains(id)) item,
  ];

  /// Visitas novas à espera, por talhão (a lista de talhões escreve quantas).
  int waitingVisitsOf(int fieldId) => _all
      .where(
        (i) =>
            i.entity == 'visits' &&
            i.kind == OutboxKinds.create &&
            i.data['fieldId'] == fieldId,
      )
      .length;

  Future<void> start() async {
    final database = _database;
    if (database == null || _watch != null) return;
    final session = _session;
    final db = await database();
    if (session != _session || _watch != null) return;
    _coordinator?.addListener(_refilter);
    _watch =
        (db.select(db.outboxEntries)..orderBy([(e) => OrderingTerm.asc(e.seq)]))
            .watch()
            .asyncMap((entries) => _group(db, entries))
            .listen(
              (groups) {
                if (session == _session) _apply(groups);
              },
              // O banco fechou no meio da leitura (a conta saiu): a próxima conta recomeça.
              onError: (Object e) =>
                  debugPrint('Fila de envios não lida: ${e.runtimeType}'),
            );
  }

  /// Dá outra chance a um pedido parado, com a mesma chave: trocar duplicaria um
  /// registro que o servidor pode já ter criado. Só o 409 de chave gasta troca, no motor.
  Future<void> retry(PendingItem item) async {
    final db = await _db();
    await db.transaction(() async {
      for (final seq in item.seqs) {
        final entry = await (db.select(
          db.outboxEntries,
        )..where((e) => e.seq.equals(seq))).getSingleOrNull();
        if (entry == null || entry.state == OutboxStates.pending) continue;
        await (db.update(
          db.outboxEntries,
        )..where((e) => e.seq.equals(seq))).write(
          OutboxEntriesCompanion(
            state: const Value(OutboxStates.pending),
            lastError: const Value(null),
            attempts: const Value(0),
          ),
        );
      }
    });
    unawaited(_coordinator?.sync());
  }

  /// A pessoa desiste do envio. Criação some junto com o registro, as fotos e o que
  /// dependia dela, que nunca mais poderia subir; alteração volta ao que o registro
  /// era; exclusão devolve o registro.
  Future<void> discard(PendingItem item) async {
    final db = await _db();
    final files = <String>[];
    final refetch = <String>{};
    await db.transaction(() async {
      // O estado é relido aqui: o que subiu ou mudou desde que a tela desenhou a
      // lista não pode ser levado junto.
      final fresh = await _group(db, await db.select(db.outboxEntries).get());
      final current = fresh.where((i) => _lineOf(i) == _lineOf(item)).firstOrNull;
      if (current == null) return;
      final targets = [
        current,
        if (current.kind == OutboxKinds.create) ..._dependentsIn(current, fresh),
      ];
      _discarded.addAll(targets.expand((t) => t.seqs));
      // Do fim para o começo: quem depende sai antes daquilo de que depende.
      for (final target in targets.reversed) {
        files.addAll(await _drop(db, target, refetch));
      }
      for (final entity in refetch) {
        await db.into(db.syncCursors).insertOnConflictUpdate(
          SyncCursorsCompanion.insert(entity: entity, cursor: const Value(null)),
        );
      }
    });
    await _deleteFiles(files);
    if (refetch.isNotEmpty) unawaited(_coordinator?.sync());
  }

  /// Tira uma linha da fila e devolve os arquivos que ela deixou sem dono.
  Future<List<String>> _drop(
    AppDatabase db,
    PendingItem item,
    Set<String> refetch,
  ) async {
    final entries =
        await (db.select(db.outboxEntries)
              ..where((e) => e.seq.isIn(item.seqs))
              ..orderBy([(e) => OrderingTerm.desc(e.seq)]))
            .get();
    if (item.kind == OutboxKinds.create) {
      await (db.delete(
        db.outboxEntries,
      )..where((e) => e.localId.equals(item.localId))).go();
      await (db.delete(
        db.localRecords,
      )..where((r) => r.localId.equals(item.localId))).go();
      return _filesOf(entries);
    }
    for (final entry in entries) {
      await _undo(db, entry, refetch);
      await (db.delete(
        db.outboxEntries,
      )..where((e) => e.seq.equals(entry.seq))).go();
    }
    return _filesOf(entries);
  }

  /// Tira da fila as fotos de um registro que a pessoa excluiu, e os arquivos delas.
  Future<void> dropPhotos(String entity, int id) async {
    final db = await _db();
    final row =
        await (db.select(db.localRecords)..where(
              (r) =>
                  r.entity.equals(entity) &
                  (id < 0 ? r.tempId.equals(id) : r.serverId.equals(id)),
            ))
            .getSingleOrNull();
    if (row == null) return;
    final entries =
        await (db.select(db.outboxEntries)..where(
              (e) =>
                  e.localId.equals(row.localId) &
                  e.kind.equals(OutboxKinds.photo),
            ))
            .get();
    _discarded.addAll(entries.map((e) => e.seq));
    await (db.delete(db.outboxEntries)..where(
          (e) =>
              e.localId.equals(row.localId) & e.kind.equals(OutboxKinds.photo),
        ))
        .go();
    await _deleteFiles(_filesOf(entries));
  }

  /// Apaga os arquivos que esperam envio (ao sair apagando tudo).
  Future<void> deleteUnsentFiles() async {
    final db = await _db();
    await _deleteFiles(_filesOf(await db.select(db.outboxEntries).get()));
  }

  @override
  void closeAccount() {
    _session++;
    _watch?.cancel();
    _watch = null;
    _coordinator?.removeListener(_refilter);
    _all = const [];
    _shown = const [];
    _tracked.clear();
    _discarded.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _watch?.cancel();
    _coordinator?.removeListener(_refilter);
    notices.dispose();
    super.dispose();
  }

  Future<AppDatabase> _db() {
    final database = _database;
    if (database == null) throw StateError('Fila sem banco.');
    return database();
  }

  void _apply(List<PendingItem> groups) {
    _all = groups;
    _shown = _visible(groups);
    _announceSent(groups);
    notifyListeners();
  }

  /// A atividade do motor mudou: o que aparece na lista pode ter mudado.
  void _refilter() {
    _shown = _visible(_all);
    for (final item in _shown) {
      _tracked[item.localId] = _Tracked(item.seqs, _titleOf(item));
    }
    notifyListeners();
  }

  /// Parado, preso atrás de um parado, já tentado, ou sem sinal: o que só espera a
  /// vez do motor fica de fora.
  List<PendingItem> _visible(List<PendingItem> groups) {
    final activity = _coordinator?.activity;
    final blind =
        activity == SyncActivity.offline || activity == SyncActivity.error;
    final held = _behind({
      for (final item in groups)
        if (item.stopped) _lineOf(item),
    }, groups).toSet();
    return [
      for (final item in groups)
        if (held.contains(item) || item.attempts > 0 || blind) item,
    ];
  }

  /// As linhas de [roots] (pelo primeiro pedido de cada uma) e tudo o que depende
  /// delas, na ordem de [items]: as linhas seguintes do mesmo registro, e as de
  /// quem cita um registro cuja criação está entre elas.
  static List<PendingItem> _behind(Set<int> roots, List<PendingItem> items) {
    final reached = {...roots};
    var grew = true;
    while (grew) {
      grew = false;
      for (final item in items) {
        if (reached.contains(_lineOf(item))) continue;
        final blocked = items.any(
          (r) =>
              reached.contains(_lineOf(r)) &&
              ((r.localId == item.localId && _lineOf(r) < _lineOf(item)) ||
                  (r.kind == OutboxKinds.create && item.dependsOn.contains(r.localId))),
        );
        if (blocked) {
          reached.add(_lineOf(item));
          grew = true;
        }
      }
    }
    return [
      for (final item in items)
        if (reached.contains(_lineOf(item))) item,
    ];
  }

  /// Linha que apareceu na lista e sumiu da fila sem a pessoa descartar: subiu.
  void _announceSent(List<PendingItem> groups) {
    final present = {for (final g in groups) ...g.seqs};
    for (final item in _shown) {
      _tracked.putIfAbsent(
        item.localId,
        () => _Tracked(item.seqs, _titleOf(item)),
      );
      _tracked[item.localId]!.seqs.addAll(item.seqs);
    }
    var sent = false;
    for (final entry in _tracked.entries.toList()) {
      final tracked = entry.value;
      if (tracked.seqs.any(present.contains)) continue;
      _tracked.remove(entry.key);
      if (tracked.seqs.every(_discarded.contains)) continue;
      notices.record(entry.key, tracked.title);
      sent = true;
    }
    _discarded.removeWhere((seq) => !present.contains(seq));
    if (sent) notices.flush();
  }

  static String _titleOf(PendingItem item) {
    final title =
        item.data['title'] ?? item.data['name'] ?? item.data['identification'];
    return title is String && title.isNotEmpty ? title : 'Alteração';
  }

  Future<List<PendingItem>> _group(
    AppDatabase db,
    List<OutboxEntry> entries,
  ) async {
    if (entries.isEmpty) return const [];
    final ids = entries.map((e) => e.localId).toSet();
    final rows = await (db.select(
      db.localRecords,
    )..where((r) => r.localId.isIn(ids))).get();
    final records = {for (final r in rows) r.localId: r};

    final byRecord = <String, List<OutboxEntry>>{};
    for (final e in entries) {
      byRecord.putIfAbsent(e.localId, () => []).add(e);
    }
    final groups = <PendingItem>[];
    for (final group in byRecord.entries) {
      final record = records[group.key];
      // Escondido por exclusão em árvore: o pedido só espera a decisão sobre a raiz.
      if (record != null && record.deleted) {
        group.value.removeWhere((e) => e.kind != OutboxKinds.delete);
        if (group.value.isEmpty) continue;
      }
      final data = record == null
          ? const <String, dynamic>{}
          : jsonDecode(record.dataJson) as Map<String, dynamic>;
      final ids = record == null
          ? const <int>[]
          : [?record.serverId, ?record.tempId];
      final photos = group.value
          .where((e) => e.kind == OutboxKinds.photo)
          .toList();
      final others = group.value
          .where((e) => e.kind != OutboxKinds.photo)
          .toList();
      final create = others
          .where((e) => e.kind == OutboxKinds.create)
          .firstOrNull;
      if (create != null) {
        groups.add(
          _item(create, [...others, ...photos], data, ids, photos.length),
        );
        continue;
      }
      for (final e in others) {
        groups.add(_item(e, [e], data, ids, 0));
      }
      if (photos.isNotEmpty) {
        groups.add(_item(photos.first, photos, data, ids, photos.length));
      }
    }
    groups.sort((a, b) => a.seqs.first.compareTo(b.seqs.first));
    return groups;
  }

  PendingItem _item(
    OutboxEntry lead,
    List<OutboxEntry> members,
    Map<String, dynamic> data,
    List<int> ids,
    int photos,
  ) {
    final stopped = members
        .where((e) => e.state != OutboxStates.pending)
        .firstOrNull;
    return PendingItem(
      localId: lead.localId,
      entity: lead.entity,
      kind: lead.kind,
      seqs: [for (final e in members) e.seq],
      data: data,
      ids: ids,
      photoCount: photos,
      state: stopped?.state ?? OutboxStates.pending,
      attempts: members.fold(0, (a, e) => a > e.attempts ? a : e.attempts),
      error: stopped == null ? null : (stopped.lastError ?? _conflictText),
      dependsOn: {
        for (final e in members) ...referencedLocalIds(_requestOf(e)),
      }..remove(lead.localId),
      createdAt: lead.createdAt,
      conflict: stopped == null ? null : ConflictData.fromEntry(stopped),
    );
  }

  static const _conflictText =
      'Este registro mudou no servidor antes do envio. Veja as duas versões e escolha qual manter.';

  /// Volta o registro ao que o servidor tem. Com a versão dele guardada (conflito),
  /// usa essa e o ETag dela. Sem ela, a descida pode ter pulado o registro enquanto
  /// o pedido esperava (mudança ou exclusão), e o cursor já passou: a entidade
  /// recomeça do zero na próxima rodada, e o que o servidor não tem mais sai daqui.
  Future<void> _undo(AppDatabase db, OutboxEntry entry, Set<String> refetch) async {
    final where = db.update(db.localRecords)
      ..where((r) => r.localId.equals(entry.localId));
    final isDelete = entry.kind == OutboxKinds.delete;
    if (isDelete) {
      await where.write(const LocalRecordsCompanion(deleted: Value(false)));
      await _restoreTree(db, entry.localId);
    }
    if (entry.kind == OutboxKinds.photo) return;
    final server = entry.serverJson;
    if (server != null) {
      await where.write(
        LocalRecordsCompanion(
          dataJson: Value(server),
          etag: Value(entry.baseEtag),
        ),
      );
      return;
    }
    refetch.add(entry.entity);
    if (!isDelete && entry.baseJson != null) {
      await where.write(
        LocalRecordsCompanion(dataJson: Value(entry.baseJson!)),
      );
    }
  }

  /// Exclusão em árvore descartada: os filhos que ela escondeu voltam, menos os que
  /// a pessoa excluiu por conta própria.
  Future<void> _restoreTree(AppDatabase db, String rootLocalId) async {
    final below = await descendantsOf(db, rootLocalId);
    if (below.isEmpty) return;
    final deleting = {
      for (final e in await (db.select(db.outboxEntries)
            ..where((e) => e.localId.isIn(below) & e.kind.equals(OutboxKinds.delete)))
          .get())
        e.localId,
    };
    await (db.update(db.localRecords)
          ..where((r) => r.localId.isIn(below) & r.localId.isNotIn(deleting)))
        .write(const LocalRecordsCompanion(deleted: Value(false)));
  }

  static SyncRequest _requestOf(OutboxEntry entry) => SyncRequest.fromJson(
    jsonDecode(entry.payloadJson) as Map<String, dynamic>,
  );

  static List<String> _filesOf(List<OutboxEntry> entries) => [
    for (final e in entries)
      if (_requestOf(e) case final r when r.deleteFileAfterSend && r.filePath != null)
        r.filePath!,
  ];

  static Future<void> _deleteFiles(List<String> paths) async {
    for (final path in paths) {
      try {
        await File(path).delete();
      } on FileSystemException {
        // já não existe
      }
    }
  }
}

class _Tracked {
  _Tracked(Iterable<int> seqs, this.title) : seqs = {...seqs};

  final Set<int> seqs;
  final String title;
}
