import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'app_database.g.dart';

/// Espelho local de um registro do servidor ou criado no aparelho.
///
/// Uma tabela só para as 11 entidades: as telas leem os modelos a partir do JSON
/// do servidor, e campo novo no backend não exige migração aqui. As colunas
/// existem só para filtrar e ordenar.
@TableIndex(name: 'idx_records_parent', columns: {#entity, #parentLocalId})
@TableIndex(name: 'idx_records_day', columns: {#entity, #day})
@TableIndex(name: 'idx_records_sort', columns: {#entity, #sortKey})
class LocalRecords extends Table {
  TextColumn get localId => text()();
  TextColumn get entity => text()();

  /// Nulo até o servidor confirmar a criação.
  IntColumn get serverId => integer().nullable()();
  TextColumn get parentLocalId => text().nullable()();
  DateTimeColumn get day => dateTime().nullable()();
  TextColumn get sortKey => text().nullable()();

  /// Texto sem acento e em minúsculas, para a busca sem sinal.
  TextColumn get searchText => text().nullable()();
  TextColumn get dataJson => text()();
  TextColumn get etag => text().nullable()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {localId};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {entity, serverId},
  ];
}

/// Pedido de envio ao servidor, gravado na mesma transação do dado que o gerou.
class OutboxEntries extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get opId => text().unique()();
  TextColumn get entity => text()();
  TextColumn get localId => text()();
  TextColumn get kind => text()();
  TextColumn get payloadJson => text()();

  /// Como o registro estava ao ser baixado: a junção em 3 vias precisa dele.
  TextColumn get baseJson => text().nullable()();
  TextColumn get baseEtag => text().nullable()();

  /// Pedido que precisa subir antes deste; recusado, trava só quem depende dele.
  IntColumn get dependsOn => integer().nullable().references(OutboxEntries, #seq)();
  TextColumn get state => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Até onde cada entidade já foi baixada.
class SyncCursors extends Table {
  TextColumn get entity => text()();
  TextColumn get cursor => text().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {entity};
}

/// Mesmo campo mudado aqui e no servidor: fica até a pessoa escolher.
class ConflictEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get localId => text()();
  TextColumn get baseJson => text().nullable()();
  TextColumn get localJson => text()();
  TextColumn get serverJson => text()();
  DateTimeColumn get createdAt => dateTime()();
}

@DriftDatabase(
  tables: [LocalRecords, OutboxEntries, SyncCursors, ConflictEntries],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// Abre o arquivo cifrado. Sem o SQLite cifrado embutido, recusa abrir: dado do
/// produtor nunca fica em claro por engano de build. A chave errada também para
/// aqui, porque o primeiro `SELECT` não consegue ler o arquivo.
QueryExecutor openEncrypted(File file, String hexKey) {
  return NativeDatabase.createInBackground(
    file,
    setup: (raw) {
      if (raw.select('PRAGMA cipher;').isEmpty) {
        throw StateError('SQLite sem cifra: o banco não foi aberto.');
      }
      raw.execute("PRAGMA key = '$hexKey';");
      raw.select('SELECT count(*) FROM sqlite_master;');
    },
  );
}
