import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../agenda/models.dart';

/// Escrita de talhão no aparelho. A leitura da lista e da ficha vem da agenda.
class FieldRepository {
  FieldRepository(this._local);

  final LocalData _local;

  /// O talhão como está no aparelho, ou nulo se não existe mais.
  Future<Field?> find(int id) async {
    final data = await _local.byId('fields', id);
    return data == null ? null : Field.fromJson(data);
  }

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

  /// Marca o ponto do talhão. Sobe como pedido próprio (`location`), nunca fundido ao
  /// cadastro: o servidor tem um endereço só para isso (`PATCH /fields/{id}/location`).
  Future<Field> saveLocation(int id, {required double latitude, required double longitude}) async {
    final data = {...?await _local.byId('fields', id), 'latitude': latitude, 'longitude': longitude};
    await _local.update(
      'fields',
      id,
      data: data,
      kind: 'location',
      request: SyncRequest(
        method: 'PATCH',
        path: '/fields/${await _local.refOf('fields', id)}/location',
        body: {'latitude': latitude, 'longitude': longitude},
      ),
    );
    return Field.fromJson(data);
  }

  /// Some com o que está dentro dele, como o servidor faz.
  Future<void> delete(int id) async {
    await _local.deleteTree(
      'fields',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/fields/${await _local.refOf('fields', id)}',
      ),
    );
  }
}
