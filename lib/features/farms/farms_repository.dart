import '../../core/data/paged_list.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../agenda/models.dart';
import '../field/field_repository.dart';
import '../registers/load_state.dart';
import 'farm_models.dart';

/// Fazendas e os talhões de uma fazenda, lidos e gravados no aparelho.
class FarmsRepository {
  FarmsRepository(this._local);

  static const pageSize = 20;

  final LocalData _local;

  /// Fazendas por nome; com [producerId], só as dele.
  PageLoader<FarmDetails> loader({int? producerId}) => (page) async {
        final result = await _local.page('farms', page: page, size: pageSize, parentId: producerId);
        return result.withItems([for (final json in result.items) await _read(json)]);
      };

  /// Talhões de uma fazenda, por identificação.
  PageLoader<Field> fieldsLoader(int farmId) => (page) async {
        final result = await _local.page('fields', page: page, size: pageSize, parentId: farmId);
        return result.withItems(result.items.map(Field.fromJson).toList());
      };

  Future<FarmDetails> find(int id) async {
    final json = await _local.byId('farms', id);
    if (json == null) throw const RecordNotOnDevice();
    return _read(json);
  }

  /// Na edição o produtor não muda (`UpdateFarmRequest` não tem `producerId`).
  Future<FarmDetails> save({
    int? id,
    required String name,
    required String city,
    required String state,
    int? producerId,
    String? clientRequestId,
  }) async {
    final fields = {'name': name.trim(), 'city': city.trim(), 'state': state.trim().toUpperCase()};
    if (id != null) {
      final data = {...?await _local.byId('farms', id), ...fields};
      await _local.update(
        'farms',
        id,
        data: data,
        request: SyncRequest(
          method: 'PUT',
          path: '/farms/${await _local.refOf('farms', id)}',
          body: fields,
        ),
      );
      return _read(data);
    }
    final saved = await _local.create(
      'farms',
      parentId: producerId,
      data: {...fields, 'producerId': producerId, 'fieldCount': 0},
      request: SyncRequest(
        method: 'POST',
        path: '/farms',
        body: {
          ...fields,
          'producerId': await _local.refOf('producers', producerId!),
          'clientRequestId': clientRequestId ?? newUuid(),
        },
      ),
    );
    return _read(saved);
  }

  /// A localização sobe como pedido próprio (`location`): nunca se funde ao
  /// cadastro da fazenda que ainda não subiu, que não aceita coordenada.
  Future<FarmDetails> saveLocation(int id, {required double latitude, required double longitude}) async {
    final data = {
      ...?await _local.byId('farms', id),
      'latitude': latitude,
      'longitude': longitude,
    };
    await _local.update(
      'farms',
      id,
      data: data,
      kind: 'location',
      request: SyncRequest(
        method: 'PATCH',
        path: '/farms/${await _local.refOf('farms', id)}/location',
        body: {'latitude': latitude, 'longitude': longitude},
      ),
    );
    return _read(data);
  }

  /// Some com os talhões dela, como o servidor faz.
  Future<void> delete(int id) async {
    final fields = FieldRepository(_local);
    for (final field in await _local.all('fields', parentId: id)) {
      await fields.delete(field['id'] as int);
    }
    await _local.delete(
      'farms',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/farms/${await _local.refOf('farms', id)}',
      ),
    );
  }

  /// A contagem de talhões sai do banco: é a que a pessoa vê ao criar e excluir.
  Future<FarmDetails> _read(Map<String, dynamic> json) async {
    final fields = await _local.all('fields', parentId: json['id'] as int);
    return FarmDetails.fromJson({...json, 'fieldCount': fields.length});
  }
}
