/// Safra (ciclo de cultura) de um talhão, como o backend devolve em `CycleResponse`.
class Cycle {
  const Cycle({
    required this.id,
    required this.fieldId,
    required this.name,
    required this.startDate,
    required this.active,
    this.culture,
    this.endDate,
    this.harvestedBags,
    this.harvestedAreaHectares,
    this.salePricePerBag,
    this.expectedSalePricePerBag,
  });

  final int id;
  final int fieldId;
  final String name;
  final String? culture;
  final DateTime startDate;

  /// Data de encerramento; vazia enquanto a safra está em andamento.
  final DateTime? endDate;
  final bool active;

  /// Colheita lançada (romaneio); vazia até o primeiro lançamento.
  final double? harvestedBags;
  final double? harvestedAreaHectares;
  final double? salePricePerBag;

  /// Preço esperado da saca, digitado antes da colheita.
  final double? expectedSalePricePerBag;

  factory Cycle.fromJson(Map<String, dynamic> j) => Cycle(
        id: j['id'] as int,
        fieldId: j['fieldId'] as int,
        name: (j['name'] ?? '') as String,
        culture: j['culture'] as String?,
        startDate: DateTime.tryParse('${j['startDate']}') ?? DateTime(1970),
        endDate: j['endDate'] is String ? DateTime.tryParse(j['endDate'] as String) : null,
        active: j['status'] == 'ACTIVE',
        harvestedBags: _number(j['harvestedBags']),
        harvestedAreaHectares: _number(j['harvestedAreaHectares']),
        salePricePerBag: _number(j['salePricePerBag']),
        expectedSalePricePerBag: _number(j['expectedSalePricePerBag']),
      );
}

double? _number(Object? v) => v is num ? v.toDouble() : null;

/// Conta econômica da safra, como o servidor devolve em `CycleResultResponse`
/// (Embrapa, Circular Técnica 102). Todo número pode vir nulo: sem colheita,
/// preço ou custo, o servidor não inventa valor.
class CycleResult {
  const CycleResult({
    required this.cycleId,
    required this.name,
    required this.active,
    required this.operationsWithoutCost,
    this.culture,
    this.totalCost,
    this.areaHectares,
    this.harvestedBags,
    this.salePricePerBag,
    this.costPerHectare,
    this.productivityBagsPerHectare,
    this.costPerBag,
    this.grossRevenue,
    this.operationalProfit,
    this.profitabilityPercent,
    this.breakEvenBagsPerHectare,
    this.expectedSalePricePerBag,
    this.breakEvenPriceSource,
  });

  final int cycleId;
  final String name;
  final String? culture;
  final bool active;
  final int operationsWithoutCost;
  final double? totalCost;
  final double? areaHectares;
  final double? harvestedBags;
  final double? salePricePerBag;
  final double? costPerHectare;
  final double? productivityBagsPerHectare;
  final double? costPerBag;
  final double? grossRevenue;
  final double? operationalProfit;
  final double? profitabilityPercent;
  final double? breakEvenBagsPerHectare;
  final double? expectedSalePricePerBag;

  /// `HARVEST` ou `EXPECTED`: qual preço o ponto de equilíbrio usou; nulo se não saiu.
  final String? breakEvenPriceSource;

  factory CycleResult.fromJson(Map<String, dynamic> j) => CycleResult(
        cycleId: j['cycleId'] as int,
        name: (j['name'] ?? '') as String,
        culture: j['culture'] as String?,
        active: j['status'] == 'ACTIVE',
        operationsWithoutCost: (j['operationsWithoutCost'] as num?)?.toInt() ?? 0,
        totalCost: _number(j['totalCost']),
        areaHectares: _number(j['areaHectares']),
        harvestedBags: _number(j['harvestedBags']),
        salePricePerBag: _number(j['salePricePerBag']),
        costPerHectare: _number(j['costPerHectare']),
        productivityBagsPerHectare: _number(j['productivityBagsPerHectare']),
        costPerBag: _number(j['costPerBag']),
        grossRevenue: _number(j['grossRevenue']),
        operationalProfit: _number(j['operationalProfit']),
        profitabilityPercent: _number(j['profitabilityPercent']),
        breakEvenBagsPerHectare: _number(j['breakEvenBagsPerHectare']),
        expectedSalePricePerBag: _number(j['expectedSalePricePerBag']),
        breakEvenPriceSource: j['breakEvenPriceSource'] as String?,
      );
}
