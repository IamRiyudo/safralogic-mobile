import 'package:dio/dio.dart';

import '../../core/data/paged_list.dart';
import '../../core/storage/json_store.dart';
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

/// Busca fazendas, talhões, operações e visitas na API e guarda uma cópia
/// no aparelho, para a agenda e a ficha do talhão abrirem sem sinal.
class AgendaRepository {
  AgendaRepository({required this._dio, JsonStore? store})
      : _store = store ?? JsonStore();

  final Dio _dio;
  final JsonStore _store;

  static const _file = 'agenda';
  static const _pageSize = 200;

  Future<AgendaSnapshot?> loadLocal() async =>
      AgendaSnapshot.fromJson(await _store.read(_file));

  Future<void> clearLocal() => _store.delete(_file);

  /// Baixa tudo de novo. Lança DioException se não houver conexão.
  /// Só guarda no aparelho se [isCurrent] confirmar que a conta ainda é a mesma.
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async {
    final results = await Future.wait([
      _all('/farms', sort: ['name,asc', 'id,asc']),
      _all('/fields', sort: ['identification,asc', 'id,asc']),
      _all('/operations', sort: ['date,asc', 'id,asc']),
      _all('/agricultural-libraries', sort: ['name,asc', 'id,asc']),
    ]);
    final farms = results[0].map(Farm.fromJson).toList();
    final fields = results[1].map(Field.fromJson).toList();
    final operations = results[2].map(Operation.fromJson).toList();
    final library = results[3].map(LibraryItem.fromJson).toList();

    // Busca talhão por talhão para trazer só a safra ativa. A rota geral
    // GET /visits entra junto do motor de sincronização.
    final visitLists = await Future.wait(fields.map(_visitsOf));
    final visits = visitLists.expand((l) => l).map(Visit.fromJson).toList();

    final snapshot = AgendaSnapshot(
      syncedAt: DateTime.now(),
      farms: farms,
      fields: fields,
      operations: operations,
      visits: visits,
      library: library,
    );
    if (isCurrent?.call() ?? true) await _store.write(_file, snapshot.toJson());
    return snapshot;
  }

  /// Visitas do ciclo ativo do talhão. Sem ciclo ativo o backend novo responde
  /// 200 vazio; o 404 só vem de backend antigo e continua tratado como "sem visitas".
  Future<List<Map<String, dynamic>>> _visitsOf(Field field) async {
    try {
      return await _page('/fields/${field.id}/visits', {'size': 50, 'sort': 'date,desc'});
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const [];
      rethrow;
    }
  }

  /// Todas as páginas de uma lista. Parar na primeira cortaria os registros
  /// mais novos sem aviso. O `id` no fim da ordem impede que dois registros de
  /// mesmo valor troquem de lugar entre uma página e outra.
  Future<List<Map<String, dynamic>>> _all(
    String path, {
    required List<String> sort,
  }) async {
    final items = <Map<String, dynamic>>[];
    for (var page = 0; ; page++) {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: {'page': page, 'size': _pageSize, 'sort': sort},
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        return (data as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      }
      final result = PageResult<Map<String, dynamic>>.fromJson(data, (item) => item);
      items.addAll(result.items);
      if (result.isLast || result.items.isEmpty) return items;
    }
  }

  /// As listas da API vêm paginadas: os itens ficam em "content".
  Future<List<Map<String, dynamic>>> _page(
    String path,
    Map<String, dynamic> query,
  ) async {
    final response = await _dio.get<dynamic>(path, queryParameters: query);
    final data = response.data;
    final content = data is Map<String, dynamic> ? data['content'] : data;
    return (content as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }
}
