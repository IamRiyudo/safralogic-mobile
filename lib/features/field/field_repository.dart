import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../agenda/models.dart';

/// Escrita de talhão no aparelho. A leitura da lista e da ficha vem da agenda.
class FieldRepository {
  FieldRepository(this._local);

  final LocalData _local;

  /// Na edição a fazenda não muda (`UpdateFieldRequest` não tem `farmId`).
  Future<Field> save({
    int? id,
    int? farmId,
    required String identification,
    required double area,
    required String soilType,
    String crop = '',
    String? clientRequestId,
  }) async {
    final trimmedCrop = crop.trim();
    final fields = {
      'identification': identification.trim(),
      'area': area,
      'soilType': soilType.trim(),
    };
    if (id != null) {
      // A cultura em branco vai como nulo: sem isso, a edição seguida de um
      // cadastro que ainda não subiu manteria a cultura antiga no pedido.
      final data = {...?await _local.byId('fields', id), ...fields, 'currentCrop': trimmedCrop.isEmpty ? null : trimmedCrop};
      await _local.update(
        'fields',
        id,
        data: data,
        request: SyncRequest(
          method: 'PUT',
          path: '/fields/${await _local.refOf('fields', id)}',
          body: {...fields, 'currentCrop': trimmedCrop.isEmpty ? null : trimmedCrop},
        ),
      );
      return Field.fromJson(data);
    }
    final saved = await _local.create(
      'fields',
      parentId: farmId,
      data: {...fields, 'farmId': farmId, 'currentCrop': ?(trimmedCrop.isEmpty ? null : trimmedCrop)},
      request: SyncRequest(
        method: 'POST',
        path: '/fields',
        body: {
          ...fields,
          'farmId': await _local.refOf('farms', farmId!),
          'currentCrop': ?(trimmedCrop.isEmpty ? null : trimmedCrop),
          'clientRequestId': clientRequestId ?? newUuid(),
        },
      ),
    );
    return Field.fromJson(saved);
  }

  /// Some com o que está dentro dele, como o servidor faz. Operação enviada tem
  /// rota de exclusão e vai para a fila. O que nasceu no aparelho e nunca subiu é
  /// descartado com o pedido pendente, para a fila não citar um talhão que não
  /// existe mais. O que já subiu e não tem rota própria (safra, visita, análise de
  /// solo) sai do aparelho quando a descida trouxer a exclusão do servidor.
  Future<void> delete(int id) async {
    for (final entity in _unsentChildren) {
      await _discardUnsent(entity, id);
    }
    for (final operation in await _local.all('operations', parentId: id)) {
      final operationId = operation['id'] as int;
      await _local.delete(
        'operations',
        operationId,
        request: SyncRequest(
          method: 'DELETE',
          path: '/operations/${await _local.refOf('operations', operationId)}',
        ),
      );
    }
    await _local.delete(
      'fields',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/fields/${await _local.refOf('fields', id)}',
      ),
    );
  }

  /// Descarta os registros de [entity] deste pai que nunca subiram, filhos antes.
  Future<void> _discardUnsent(String entity, int parentId) async {
    for (final row in await _local.all(entity, parentId: parentId)) {
      final id = row['id'] as int;
      if (id >= 0) continue;
      final child = _layersOf[entity];
      if (child != null) await _discardUnsent(child, id);
      // Registro sem id do servidor não chama a rota: o pedido abaixo não é enviado.
      await _local.delete(entity, id, request: const SyncRequest(method: 'DELETE', path: '/unsent'));
    }
  }
}

const _unsentChildren = ['cycles', 'visits', 'soil-analyses', 'soil-calculations'];
const _layersOf = {'soil-analyses': 'soil-analysis-layers'};
