import '../../core/data/paged_list.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/sync/engine/sync_entities.dart';
import '../agenda/models.dart';
import 'library_types.dart';

/// Biblioteca agrícola do aparelho. Lê e grava no banco local; o envio para
/// `/agricultural-libraries` fica com o motor. Os itens usam o [LibraryItem] da
/// agenda, o mesmo do seletor de diagnóstico da visita, que enxerga o item
/// criado sem sinal na hora.
class LibraryRepository {
  LibraryRepository({required this._local});

  static const pageSize = 20;
  static const _entity = 'library';
  static const _path = '/agricultural-libraries';

  final LocalData _local;

  /// Uma página por nome, sem acento nem caixa. O tipo não é coluna do banco:
  /// com filtro de tipo, o filtro e a página saem da lista inteira (o catálogo é
  /// pequeno).
  Future<PageResult<LibraryItem>> listPage(
    int page, {
    LibraryType? type,
    String name = '',
  }) async {
    if (type == null) {
      final result = await _local.page(_entity, page: page, size: pageSize, search: name);
      return PageResult(
        items: result.items.map(LibraryItem.fromJson).toList(),
        totalElements: result.totalElements,
        pageNumber: result.pageNumber,
        isLast: result.isLast,
      );
    }
    final term = searchable(name.trim());
    final matching = (await _local.all(_entity))
        .map(LibraryItem.fromJson)
        .where((i) => i.type == type.wire && searchable(i.name).contains(term))
        .toList();
    final from = (page * pageSize).clamp(0, matching.length);
    final to = (from + pageSize).clamp(0, matching.length);
    return PageResult(
      items: matching.sublist(from, to),
      totalElements: matching.length,
      pageNumber: page,
      isLast: to >= matching.length,
    );
  }

  /// [clientRequestId] é gerado uma vez por formulário: reenviar não duplica.
  Future<LibraryItem> create({
    required String name,
    required LibraryType type,
    required String clientRequestId,
  }) async {
    final body = _body(name, type);
    final saved = await _local.create(
      _entity,
      data: body,
      request: SyncRequest(
        method: 'POST',
        path: _path,
        body: {...body, 'clientRequestId': clientRequestId},
      ),
    );
    return LibraryItem.fromJson(saved);
  }

  Future<LibraryItem> update(int id, {required String name, required LibraryType type}) async {
    final body = _body(name, type);
    final data = {...?await _local.byId(_entity, id), ...body};
    await _local.update(
      _entity,
      id,
      data: data,
      request: SyncRequest(
        method: 'PUT',
        path: '$_path/${await _local.refOf(_entity, id)}',
        body: body,
      ),
    );
    return LibraryItem.fromJson(data);
  }

  Future<void> delete(int id) async {
    await _local.delete(
      _entity,
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '$_path/${await _local.refOf(_entity, id)}',
      ),
    );
  }

  Map<String, dynamic> _body(String name, LibraryType type) =>
      {'name': name.trim(), 'type': type.wire};
}
