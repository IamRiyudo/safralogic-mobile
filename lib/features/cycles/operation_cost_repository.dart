import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';

/// Custo das operações, no aparelho: lista o que está sem custo e troca só o
/// custo (PATCH `/operations/{id}/cost`), também de operação concluída. O servidor
/// decide (safra encerrada recusa) e a recusa fica na fila de envio.
class OperationCostRepository {
  OperationCostRepository(this._local);

  final LocalData _local;

  /// Operações da safra ainda sem custo, da mais recente à mais antiga.
  Future<List<Map<String, dynamic>>> withoutCost({required int fieldId, required int cycleId}) async {
    final rows = await _local.all('operations', parentId: fieldId, order: LocalOrder.newestFirst);
    return rows.where((o) => int.tryParse('${o['cycleId']}') == cycleId && o['cost'] == null).toList();
  }

  /// `null` deixa a operação sem custo; zero declara que não custou nada.
  Future<void> update(int operationId, double? cost) async {
    final current = await _local.byId('operations', operationId);
    await _local.update(
      'operations',
      operationId,
      kind: 'cost',
      data: {...?current, 'cost': cost},
      request: SyncRequest(
        method: 'PATCH',
        path: '/operations/${await _local.refOf('operations', operationId)}/cost',
        body: {'cost': cost},
      ),
    );
  }
}
