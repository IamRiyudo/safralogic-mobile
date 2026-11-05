import 'dart:convert';

import 'package:drift/drift.dart';

import '../../data/paged_list.dart';
import '../../db/app_database.dart';
import 'record_store.dart';
import 'sync_entities.dart';

/// Ordem de uma lista do aparelho.
enum LocalOrder { name, newestFirst, oldestFirst }

/// A porta das telas para os dados do aparelho. Os repositórios falam com ela e não
/// sabem se há sinal: leitura vem do banco, escrita grava e entra na fila.
///
/// Os registros guardam o JSON do servidor, então os modelos seguem lendo pelos
/// mesmos `fromJson`. O que ainda não subiu tem id negativo.
class LocalData {
  LocalData({
    required this._database,
    required this._onWrite,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Future<AppDatabase> Function() _database;
  final void Function() _onWrite;
  final DateTime Function() _clock;

  /// Avisa quando algo mudou no aparelho, para a tela reler.
  Stream<void> get changes async* {
    final db = await _database();
    yield* db.tableUpdates(TableUpdateQuery.onTable(db.localRecords)).map((_) {});
  }

  /// Se a primeira descida já terminou: sem ela, lista vazia não quer dizer nada.
  Future<bool> hasSynced() async {
    final db = await _database();
    final last = syncEntities.last.path;
    final row = await (db.select(db.syncCursors)..where((c) => c.entity.equals(last)))
        .getSingleOrNull();
    return row != null;
  }

  /// Guarda a previsão da fazenda, no lugar da anterior.
  Future<void> saveForecast(int farmId, DateTime fetchedAt, String daysJson) async {
    final db = await _database();
    await db.into(db.weatherForecasts).insertOnConflictUpdate(
      WeatherForecastsCompanion.insert(farmId: Value(farmId), fetchedAt: fetchedAt, daysJson: daysJson),
    );
  }

  /// A última previsão guardada da fazenda, ou nada se nunca foi baixada.
  Future<({DateTime fetchedAt, String daysJson})?> forecastOf(int farmId) async {
    final db = await _database();
    final row = await (db.select(db.weatherForecasts)..where((f) => f.farmId.equals(farmId))).getSingleOrNull();
    return row == null ? null : (fetchedAt: row.fetchedAt, daysJson: row.daysJson);
  }

  Future<Map<String, dynamic>?> byId(String entity, int id) async {
    final row = await _row(await _database(), entity, id);
    return row == null || row.deleted ? null : _json(row);
  }

  Future<List<Map<String, dynamic>>> all(
    String entity, {
    int? parentId,
    String? parentPath,
    LocalOrder order = LocalOrder.name,
  }) async {
    final db = await _database();
    final parent = await _parentFilter(db, entity, parentId, parentPath);
    final query = db.select(db.localRecords)..where((r) => _visible(r, entity, parent));
    _orderBy(query, order);
    return (await query.get()).map(_json).toList();
  }

  /// Uma página, no formato do `PagedList`: o repositório só troca a fonte.
  Future<PageResult<Map<String, dynamic>>> page(
    String entity, {
    required int page,
    int size = 20,
    int? parentId,
    String? parentPath,
    String? search,
    LocalOrder order = LocalOrder.name,
  }) async {
    final db = await _database();
    final parent = await _parentFilter(db, entity, parentId, parentPath);
    final term = search == null || search.trim().isEmpty ? null : searchable(search.trim());

    Expression<bool> filter($LocalRecordsTable r) {
      final base = _visible(r, entity, parent);
      return term == null ? base : base & r.searchText.contains(term);
    }

    final query = db.select(db.localRecords)
      ..where(filter)
      ..limit(size, offset: page * size);
    _orderBy(query, order);
    final rows = await query.get();

    final table = db.localRecords;
    final count = table.localId.count();
    final total = await (db.selectOnly(table)
          ..addColumns([count])
          ..where(filter(table)))
        .map((row) => row.read(count)!)
        .getSingle();

    return PageResult(
      items: rows.map(_json).toList(),
      totalElements: total,
      pageNumber: page,
      isLast: (page + 1) * size >= total,
    );
  }

  /// O id para usar em pedido: o real, ou a referência que o motor troca no envio.
  Future<Object> refOf(String entity, int id) async {
    final row = await _require(await _database(), entity, id);
    return row.serverId ?? localRef(row.localId);
  }

  /// Cria no aparelho e devolve o registro, já com o id das telas.
  Future<Map<String, dynamic>> create(
    String entity, {
    required Map<String, dynamic> data,
    required SyncRequest request,
    int? parentId,
    String? parentPath,
  }) async {
    final db = await _database();
    final config = syncEntityOf(entity);
    final tempId = newTempId();
    final saved = {...data, 'id': tempId};
    final parent = parentId == null
        ? null
        : await _require(db, parentPath ?? config.parentPath!, parentId);
    final columns = RecordColumns(config, saved);
    await RecordStore(db, clock: _clock).create(
      entity: entity,
      tempId: tempId,
      data: saved,
      request: request,
      parentLocalId: parent?.localId,
      day: columns.day,
      sortKey: columns.sortKey,
      searchText: columns.searchText,
    );
    _onWrite();
    return saved;
  }

  /// Altera o registro; [data] é como ele deve aparecer nas telas agora.
  Future<void> update(
    String entity,
    int id, {
    required Map<String, dynamic> data,
    required SyncRequest request,
    String? kind,
  }) async {
    final db = await _database();
    final row = await _require(db, entity, id);
    final columns = RecordColumns(syncEntityOf(entity), data);
    await RecordStore(db, clock: _clock).update(
      localId: row.localId,
      data: data,
      request: request,
      kind: kind,
      day: columns.day,
      sortKey: columns.sortKey,
      searchText: columns.searchText,
    );
    _onWrite();
  }

  Future<void> delete(String entity, int id, {required SyncRequest request}) async {
    final db = await _database();
    final row = await _require(db, entity, id);
    await RecordStore(db, clock: _clock).delete(localId: row.localId, request: request);
    _onWrite();
  }

  /// Exclui com tudo o que está abaixo, num pedido só: o servidor apaga em cascata.
  Future<void> deleteTree(String entity, int id, {required SyncRequest request}) async {
    final db = await _database();
    final row = await _require(db, entity, id);
    await RecordStore(db, clock: _clock).deleteTree(localId: row.localId, request: request);
    _onWrite();
  }

  /// Pedido ligado ao registro que não muda o dado: enviar uma foto, por exemplo.
  Future<void> enqueue(
    String entity,
    int id, {
    required String kind,
    required SyncRequest request,
  }) async {
    final db = await _database();
    final row = await _require(db, entity, id);
    await RecordStore(db, clock: _clock).enqueueFor(
      localId: row.localId,
      kind: kind,
      request: request,
    );
    _onWrite();
  }

  Expression<bool> _visible($LocalRecordsTable r, String entity, _Parent parent) {
    final base = r.entity.equals(entity) & r.deleted.equals(false);
    if (!parent.filtered) return base;
    return parent.localId == null ? const Constant(false) : base & r.parentLocalId.equals(parent.localId!);
  }

  void _orderBy(
    SimpleSelectStatement<$LocalRecordsTable, LocalRecord> query,
    LocalOrder order,
  ) {
    query.orderBy([
      switch (order) {
        LocalOrder.name => (r) => OrderingTerm.asc(r.sortKey),
        LocalOrder.newestFirst => (r) => OrderingTerm.desc(r.day),
        LocalOrder.oldestFirst => (r) => OrderingTerm.asc(r.day),
      },
      (r) => OrderingTerm.asc(r.localId),
    ]);
  }

  Future<_Parent> _parentFilter(
    AppDatabase db,
    String entity,
    int? parentId,
    String? parentPath,
  ) async {
    if (parentId == null) return const _Parent.none();
    final path = parentPath ?? syncEntityOf(entity).parentPath!;
    return _Parent((await _row(db, path, parentId))?.localId);
  }

  /// Corpo do pedido de criação de um registro que nunca chegou ao servidor. Registro
  /// que já subiu devolve null.
  Future<Map<String, dynamic>?> unsentBody(String entity, int id) async {
    final db = await _database();
    final row = await _row(db, entity, id);
    if (row == null || row.serverId != null) return null;
    final entry = await (db.select(db.outboxEntries)
          ..where((e) => e.localId.equals(row.localId) & e.kind.equals(OutboxKinds.create)))
        .getSingleOrNull();
    if (entry == null) return null;
    return SyncRequest.fromJson(jsonDecode(entry.payloadJson) as Map<String, dynamic>).body;
  }

  Future<LocalRecord> _require(AppDatabase db, String entity, int id) async {
    final row = await _row(db, entity, id);
    if (row == null) throw StateError('Registro $entity não está no aparelho.');
    return row;
  }

  Future<LocalRecord?> _row(AppDatabase db, String entity, int id) {
    return (db.select(db.localRecords)
          ..where(
            (r) => r.entity.equals(entity) & (id < 0 ? r.tempId.equals(id) : r.serverId.equals(id)),
          ))
        .getSingleOrNull();
  }

  static Map<String, dynamic> _json(LocalRecord row) =>
      jsonDecode(row.dataJson) as Map<String, dynamic>;
}

class _Parent {
  const _Parent(this.localId) : filtered = true;
  const _Parent.none() : localId = null, filtered = false;

  final String? localId;
  final bool filtered;
}
