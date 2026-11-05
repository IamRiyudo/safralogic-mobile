import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'app_database.g.dart';

/// Situação de um pedido na fila.
abstract final class OutboxStates {
  static const pending = 'pending';
  static const blocked = 'blocked';
  static const conflict = 'conflict';
}

/// O que um pedido faz com o registro.
abstract final class OutboxKinds {
  static const create = 'create';
  static const update = 'update';
  static const delete = 'delete';
  static const photo = 'photo';
}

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

  /// Id negativo das telas para o que nasceu no aparelho. Segue válido depois de
  /// o servidor confirmar: tela aberta com ele continua achando o registro.
  IntColumn get tempId => integer().nullable().unique()();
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
  TextColumn get state => text().withDefault(const Constant(OutboxStates.pending))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();

  /// Criação que já saiu para o servidor sem resposta definitiva: ele pode ter
  /// gravado. Enquanto for verdade, a edição não entra no corpo da criação, porque
  /// o reenvio com a mesma chave devolve o registro antigo.
  BoolColumn get maybeCreated => boolean().withDefault(const Constant(false))();

  /// Em conflito: o registro como está no servidor, ao lado da edição da pessoa.
  TextColumn get serverJson => text().nullable()();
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

/// Previsão de 16 dias de cada fazenda, baixada quando há sinal, para o risco
/// climático das operações ser calculado sem sinal. Os dias ficam em JSON, no
/// formato da rota; a tela nunca filtra por eles.
class WeatherForecasts extends Table {
  IntColumn get farmId => integer()();
  DateTimeColumn get fetchedAt => dateTime()();
  TextColumn get daysJson => text()();

  @override
  Set<Column<Object>> get primaryKey => {farmId};
}

@DriftDatabase(tables: [LocalRecords, OutboxEntries, SyncCursors, WeatherForecasts])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 3;

  /// A versão 2 acrescenta a previsão do clima; a 3, a marca "criação já enviada"
  /// na fila. Só entra tabela e coluna com padrão: nada do que já está no aparelho
  /// (registros, fila) é tocado.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(weatherForecasts);
      if (from < 3) await m.addColumn(outboxEntries, outboxEntries.maybeCreated);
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
