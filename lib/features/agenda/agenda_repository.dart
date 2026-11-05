import 'package:dio/dio.dart';

import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import 'models.dart';

/// Retrato dos dados do agrônomo guardado no aparelho.
class AgendaSnapshot {
  const AgendaSnapshot({
    required this.syncedAt,
    required this.farms,
    required this.fields,
    required this.operations,
    required this.visits,
    this.library = const [],
  });

  final DateTime syncedAt;
  final List<Farm> farms;
  final List<Field> fields;
  final List<Operation> operations;
  final List<Visit> visits;

  /// Biblioteca Agrícola do usuário, para escolher itens diagnósticos sem sinal.
  final List<LibraryItem> library;

  Map<String, dynamic> toJson() => {
        'syncedAt': syncedAt.toIso8601String(),
        'farms': farms.map((e) => e.toJson()).toList(),
        'fields': fields.map((e) => e.toJson()).toList(),
        'operations': operations.map((e) => e.toJson()).toList(),
        'visits': visits.map((e) => e.toJson()).toList(),
        'library': library.map((e) => e.toJson()).toList(),
      };

  static AgendaSnapshot? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        (json[key] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(f)
            .toList();
    return AgendaSnapshot(
      syncedAt: DateTime.tryParse('${json['syncedAt']}') ?? DateTime(1970),
      farms: list('farms', Farm.fromJson),
      fields: list('fields', Field.fromJson),
      operations: list('operations', Operation.fromJson),
      visits: list('visits', Visit.fromJson),
      library: list('library', LibraryItem.fromJson),
    );
  }
}

/// O retrato que as telas leem, montado do banco do aparelho. A atualização pelo
/// servidor fica com o motor: aqui só se pede uma rodada e se relê.
class AgendaRepository {
  AgendaRepository({this._local, this._coordinator});

  final LocalData? _local;
  final SyncCoordinator? _coordinator;

  /// Avisa quando algo mudou no aparelho, por edição ou por dado que desceu.
  Stream<void> get changes => _local?.changes ?? const Stream.empty();

  /// Nada, enquanto a primeira descida não terminou: a tela mostra o esqueleto.
  Future<AgendaSnapshot?> loadLocal() async {
    final local = _local;
    if (local == null || !await local.hasSynced()) return null;
    return _read(local);
  }

  /// Os dados da conta são apagados junto com o banco, ao sair.
  Future<void> clearLocal() async {}

  /// Roda a sincronização e relê. Lança DioException se não houver conexão, para
  /// quem chama manter o que já mostra e dizer que está sem sinal.
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async {
    final coordinator = _coordinator;
    await coordinator?.sync();
    if (coordinator?.activity == SyncActivity.offline) {
      throw DioException(
        requestOptions: RequestOptions(),
        type: DioExceptionType.connectionError,
      );
    }
    final local = _local;
    if (local == null) {
      return AgendaSnapshot(
        syncedAt: DateTime.now(),
        farms: const [],
        fields: const [],
        operations: const [],
        visits: const [],
      );
    }
    return _read(local);
  }

  Future<AgendaSnapshot> _read(LocalData local) async {
    final results = await Future.wait([
      local.all('farms'),
      local.all('fields'),
      local.all('operations', order: LocalOrder.oldestFirst),
      local.all('visits', order: LocalOrder.newestFirst),
      local.all('library'),
    ]);
    return AgendaSnapshot(
      syncedAt: DateTime.now(),
      farms: results[0].map(Farm.fromJson).toList(),
      fields: results[1].map(Field.fromJson).toList(),
      operations: results[2].map(Operation.fromJson).toList(),
      visits: results[3].map(Visit.fromJson).toList(),
      library: results[4].map(LibraryItem.fromJson).toList(),
    );
  }
}
