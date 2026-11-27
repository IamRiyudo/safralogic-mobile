import '../../core/format.dart';
import '../agenda/models.dart' show OperationType;

/// Grupo do insumo (`GrupoInsumo` do web).
enum InputGroup {
  seed('SEED', 'Sementes'),
  fertilizer('FERTILIZER', 'Fertilizantes'),
  soilCorrective('SOIL_CORRECTIVE', 'Corretivos'),
  pesticide('PESTICIDE', 'Defensivos'),
  other('OTHER', 'Outros');

  const InputGroup(this.code, this.label);
  final String code;
  final String label;

  static InputGroup parse(Object? v) =>
      values.firstWhere((g) => g.code == v, orElse: () => InputGroup.other);
}

/// Unidade do insumo (`UnidadeInsumo` do web).
enum InputUnit {
  kg('KG', 'kg'),
  ton('T', 't'),
  liter('L', 'L'),
  bag('BAG', 'saca'),
  unit('UNIT', 'unidade');

  const InputUnit(this.code, this.label);
  final String code;
  final String label;

  static InputUnit parse(Object? v) =>
      values.firstWhere((u) => u.code == v, orElse: () => InputUnit.unit);
}

/// Situação do saldo, sempre escrita: a cor do selo só reforça.
enum StockStatus {
  ok('OK', 'Em estoque'),
  belowMinimum('BELOW_MINIMUM', 'Abaixo do mínimo'),
  outOfStock('OUT_OF_STOCK', 'Sem saldo');

  const StockStatus(this.code, this.label);
  final String code;
  final String label;

  static StockStatus parse(Object? v) =>
      values.firstWhere((s) => s.code == v, orElse: () => StockStatus.ok);
}

/// Tipo de lançamento do extrato (`ROTULO_LANCAMENTO` do web).
enum MovementType {
  entry('ENTRY', 'Entrada'),
  output('OUTPUT', 'Saída por operação'),
  adjustment('ADJUSTMENT', 'Ajuste'),
  reversal('REVERSAL', 'Estorno de saída');

  const MovementType(this.code, this.label);
  final String code;
  final String label;

  static MovementType parse(Object? v) => values.firstWhere(
    (t) => t.code == v,
    orElse: () => MovementType.adjustment,
  );
}

/// 1250.5 -> "1.250,5"; até 3 casas, sem zeros à direita (`formatarQuantidade` do web).
String formatQuantity(num n) {
  final parts = n.abs().toStringAsFixed(3).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => '.',
  );
  final decimals = parts[1].replaceAll(RegExp(r'0+$'), '');
  final sign = n < 0 && (decimals.isNotEmpty || parts[0] != '0') ? '-' : '';
  return decimals.isEmpty ? '$sign$whole' : '$sign$whole,$decimals';
}

/// Insumo do estoque de uma fazenda (`Insumo` do web).
class StockItem {
  const StockItem({
    required this.id,
    required this.farmId,
    required this.name,
    required this.group,
    required this.unit,
    required this.balance,
    required this.averageCost,
    required this.stockValue,
    required this.minimum,
    required this.status,
  });

  factory StockItem.fromJson(Map<String, dynamic> json) => StockItem(
    id: (json['id'] as num).toInt(),
    farmId: (json['farmId'] as num).toInt(),
    name: json['name'] as String? ?? '',
    group: InputGroup.parse(json['category']),
    unit: InputUnit.parse(json['unit']),
    balance: (json['balance'] as num?) ?? 0,
    averageCost: (json['averageCost'] as num?) ?? 0,
    stockValue: (json['stockValue'] as num?) ?? 0,
    minimum: json['minimumBalance'] as num?,
    status: StockStatus.parse(json['status']),
  );

  final int id;
  final int farmId;
  final String name;
  final InputGroup group;
  final InputUnit unit;
  final num balance;
  final num averageCost;
  final num stockValue;
  final num? minimum;
  final StockStatus status;

  /// "1.250,5 kg".
  String get balanceText => '${formatQuantity(balance)} ${unit.label}';
}

/// Um lançamento do extrato (`Lancamento` do web).
class StockMovement {
  const StockMovement({
    required this.id,
    required this.type,
    required this.quantity,
    required this.totalCost,
    required this.date,
    required this.operationId,
    required this.note,
    required this.operationType,
    required this.operationDate,
    required this.fieldName,
    required this.fieldId,
  });

  factory StockMovement.fromJson(Map<String, dynamic> json) {
    final operation = json['operation'] as Map?;
    return StockMovement(
      id: (json['id'] as num).toInt(),
      type: MovementType.parse(json['type']),
      quantity: (json['quantity'] as num?) ?? 0,
      totalCost: (json['totalCost'] as num?) ?? 0,
      date:
          DateTime.tryParse(json['occurredOn'] as String? ?? '') ??
          DateTime(1970),
      operationId: (json['operationId'] as num?)?.toInt(),
      note: (json['note'] as String?)?.trim().isEmpty ?? true
          ? null
          : json['note'] as String,
      operationType: operation == null
          ? null
          : OperationType.parse(operation['type']),
      operationDate: operation == null
          ? null
          : DateTime.tryParse(operation['date'] as String? ?? ''),
      fieldName: operation?['fieldName'] as String?,
      fieldId: (operation?['fieldId'] as num?)?.toInt(),
    );
  }

  final int id;
  final MovementType type;
  final num quantity;
  final num totalCost;
  final DateTime date;
  final int? operationId;
  final String? note;
  final OperationType? operationType;
  final DateTime? operationDate;
  final String? fieldName;
  final int? fieldId;

  /// "+100 kg" ou "-40 kg".
  String quantityText(InputUnit unit) =>
      '${quantity > 0 ? '+' : ''}${formatQuantity(quantity)} ${unit.label}';

  /// De qual operação a saída veio, ou "Operação excluída" se ela não existe mais.
  String? get originText {
    if (operationId == null) return null;
    final type = operationType;
    final day = operationDate;
    if (type == null || day == null) return 'Operação excluída';
    return '${type.label} de ${formatDate(day)}, $fieldName';
  }
}
