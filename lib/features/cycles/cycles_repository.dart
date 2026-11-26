import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/uuid.dart';
import '../operations/operation_draft.dart';
import 'cycle_models.dart';

/// Safras do talhão, no aparelho. A API não tem edição de safra: só iniciar (nome
/// e data saem da cultura do talhão) e encerrar (data de hoje).
class CyclesRepository {
  CyclesRepository(this._local, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LocalData _local;
  final DateTime Function() _clock;

  /// Do mais recente ao mais antigo (uma safra por ciclo da cultura, sem paginação).
  Future<List<Cycle>> ofField(int fieldId) async {
    final rows = await _local.all('cycles', parentId: fieldId, order: LocalOrder.newestFirst);
    return rows.map(Cycle.fromJson).toList();
  }

  /// A safra nasce hoje e leva a cultura atual do talhão. Se o servidor já tiver
  /// outra ativa (`CYCLE_ACTIVE_ALREADY_EXISTS`), o pedido fica parado na fila.
  Future<Cycle> start(int fieldId, {String? clientRequestId}) async {
    final field = await _local.byId('fields', fieldId);
    final culture = field?['currentCrop'] as String?;
    final today = _clock();
    final startedOn = OperationDraft.dateParam(today);
    final saved = await _local.create(
      'cycles',
      parentId: fieldId,
      data: {
        'fieldId': fieldId,
        'name': cycleName(culture ?? '', today),
        'culture': culture,
        'startDate': startedOn,
        'endDate': null,
        'status': 'ACTIVE',
      },
      request: SyncRequest(
        method: 'POST',
        path: '/fields/${await _local.refOf('fields', fieldId)}/cycles',
        body: {'clientRequestId': clientRequestId ?? newUuid(), 'startedOn': startedOn},
      ),
    );
    return Cycle.fromJson(saved);
  }

  Future<Cycle> finish(int cycleId) async {
    final data = {
      ...?await _local.byId('cycles', cycleId),
      'status': 'COMPLETED',
      'endDate': OperationDraft.dateParam(_clock()),
    };
    await _local.update(
      'cycles',
      cycleId,
      data: data,
      kind: 'finalize',
      request: SyncRequest(
        method: 'PUT',
        path: '/cycles/${await _local.refOf('cycles', cycleId)}/finalize',
      ),
    );
    return Cycle.fromJson(data);
  }

  /// Lança ou corrige a colheita (PUT `/cycles/{id}/harvest`). Sem área, o servidor
  /// usa a do talhão; sem preço, a safra segue sem receita.
  Future<Cycle> recordHarvest(int cycleId, {required double bags, double? areaHectares, double? salePricePerBag}) async {
    final body = {
      'harvestedBags': bags,
      'harvestedAreaHectares': ?areaHectares,
      'salePricePerBag': ?salePricePerBag,
    };
    final data = {
      ...?await _local.byId('cycles', cycleId),
      'harvestedBags': bags,
      'harvestedAreaHectares': areaHectares,
      'salePricePerBag': salePricePerBag,
    };
    await _local.update(
      'cycles',
      cycleId,
      data: data,
      kind: 'harvest',
      request: SyncRequest(method: 'PUT', path: '/cycles/${await _local.refOf('cycles', cycleId)}/harvest', body: body),
    );
    return Cycle.fromJson(data);
  }

  /// Informa, corrige ou apaga (`null`) o preço esperado da saca.
  Future<Cycle> changeExpectedPrice(int cycleId, double? price) async {
    final data = {...?await _local.byId('cycles', cycleId), 'expectedSalePricePerBag': price};
    await _local.update(
      'cycles',
      cycleId,
      data: data,
      kind: 'expectedPrice',
      request: SyncRequest(
        method: 'PATCH',
        path: '/cycles/${await _local.refOf('cycles', cycleId)}/expected-price',
        body: {'expectedSalePricePerBag': price},
      ),
    );
    return Cycle.fromJson(data);
  }
}

/// O nome que o servidor gera (`GenerateCycleName`): a safra vira em julho.
String cycleName(String culture, DateTime start) {
  final base = start.month >= 7 ? start.year : start.year - 1;
  final short = (base + 1) % 100;
  return 'Safra $culture $base/${short.toString().padLeft(2, '0')}';
}
