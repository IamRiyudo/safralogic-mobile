import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';
import 'package:safralogic_mobile/features/agenda/sync_job_tile.dart';

PendingItem item(String entity, String kind, Map<String, dynamic> data) =>
    PendingItem(localId: 'x', entity: entity, kind: kind, seqs: const [1], data: data, state: 'pending');

void main() {
  test('a fila diz em português o que cada pedido de safra e custo faz', () {
    expect(PendingLabel.of(item('cycles', 'harvest', {'name': 'Safra Soja 2026/27'})).title, 'Lançar colheita da safra');
    expect(PendingLabel.of(item('cycles', 'expectedPrice', {'name': 'Safra Soja 2026/27'})).title,
        'Informar preço esperado da safra');
    expect(PendingLabel.of(item('cycles', 'harvest', {'name': 'Safra Soja 2026/27'})).subtitle, 'Safra Soja 2026/27');
    expect(PendingLabel.of(item('operations', 'cost', {'type': 'SPRAYING'})).title, 'Informar custo da operação');
  });
}
