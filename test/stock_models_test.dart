import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/stock/stock_models.dart';

Map<String, dynamic> itemJson({
  String status = 'OK',
  Object? minimum = 10,
  String unit = 'KG',
}) => {
  'id': 7,
  'farmId': 2,
  'name': 'Ureia 45%',
  'category': 'FERTILIZER',
  'unit': unit,
  'balance': 1250.5,
  'averageCost': 3.4,
  'stockValue': 4251.7,
  'minimumBalance': minimum,
  'status': status,
};

void main() {
  test('lê o insumo com grupo, unidade e situação escritos', () {
    final item = StockItem.fromJson(itemJson());
    expect(item.name, 'Ureia 45%');
    expect(item.group.label, 'Fertilizantes');
    expect(item.unit.label, 'kg');
    expect(item.status.label, 'Em estoque');
    expect(item.minimum, 10);
  });

  test('rótulos de grupo, unidade e situação são os do web', () {
    expect(InputGroup.parse('SEED').label, 'Sementes');
    expect(InputGroup.parse('SOIL_CORRECTIVE').label, 'Corretivos');
    expect(InputGroup.parse('PESTICIDE').label, 'Defensivos');
    expect(InputGroup.parse('OTHER').label, 'Outros');
    expect(InputUnit.parse('T').label, 't');
    expect(InputUnit.parse('BAG').label, 'saca');
    expect(InputUnit.parse('UNIT').label, 'unidade');
    expect(StockStatus.parse('BELOW_MINIMUM').label, 'Abaixo do mínimo');
    expect(StockStatus.parse('OUT_OF_STOCK').label, 'Sem saldo');
  });

  test('valor desconhecido do servidor não derruba a tela', () {
    expect(
      StockItem.fromJson(itemJson(status: 'NOVO', unit: 'XYZ')).status,
      StockStatus.ok,
    );
    expect(InputGroup.parse('NOVO'), InputGroup.other);
  });

  test('mínimo ausente fica nulo', () {
    expect(StockItem.fromJson(itemJson(minimum: null)).minimum, isNull);
  });

  test('quantidade com até 3 casas e vírgula, e saldo com a unidade', () {
    expect(formatQuantity(1250.5), '1.250,5');
    expect(formatQuantity(10), '10');
    expect(formatQuantity(0.1234), '0,123');
    expect(StockItem.fromJson(itemJson()).balanceText, '1.250,5 kg');
  });

  test('lançamento: rótulo do tipo, sinal da quantidade e origem da saída', () {
    final entry = StockMovement.fromJson({
      'id': 1,
      'itemId': 7,
      'type': 'ENTRY',
      'quantity': 100,
      'unitCost': 3.2,
      'totalCost': 320,
      'occurredOn': '2026-11-20',
      'note': 'NF 123',
    });
    expect(entry.type.label, 'Entrada');
    expect(entry.quantityText(InputUnit.kg), '+100 kg');
    expect(entry.note, 'NF 123');
    expect(entry.originText, isNull);

    final output = StockMovement.fromJson({
      'id': 2,
      'itemId': 7,
      'type': 'OUTPUT',
      'quantity': -40,
      'unitCost': 3.2,
      'totalCost': -128,
      'occurredOn': '2026-11-21',
      'operationId': 9,
      'operation': {
        'id': 9,
        'type': 'FERTILIZING',
        'date': '2026-11-16',
        'fieldId': 3,
        'fieldName': 'Talhão 01',
      },
    });
    expect(output.type.label, 'Saída por operação');
    expect(output.quantityText(InputUnit.kg), '-40 kg');
    expect(output.originText, 'Adubação de 16/11/2026, Talhão 01');
  });

  test('saída cuja operação foi excluída diz isso em texto', () {
    final m = StockMovement.fromJson({
      'id': 3,
      'itemId': 7,
      'type': 'OUTPUT',
      'quantity': -1,
      'unitCost': 1,
      'totalCost': -1,
      'occurredOn': '2026-11-21',
      'operationId': 9,
    });
    expect(m.originText, 'Operação excluída');
  });

  test('os outros tipos de lançamento', () {
    expect(MovementType.parse('ADJUSTMENT').label, 'Ajuste');
    expect(MovementType.parse('REVERSAL').label, 'Estorno de saída');
  });
}
