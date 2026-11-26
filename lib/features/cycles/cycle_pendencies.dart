import 'cycle_models.dart';

enum PendencyKind { cost, harvest, price, expectedPrice, area }

/// O que falta para a conta da safra fechar.
class Pendency {
  const Pendency(this.kind, this.title, this.effect);

  final PendencyKind kind;

  /// O que falta, dito como tarefa.
  final String title;

  /// Por que importa: quais números do resultado dependem disso.
  final String effect;
}

/// Pelo que cada número exige no servidor (`SeasonResult.calculate`), igual ao
/// `pendenciasDoResultado` do web: custo por hectare = custo e área; produtividade
/// = sacas e área; custo por saca = custo e sacas; receita = sacas e preço; lucro
/// = receita e custo; equilíbrio = custo por hectare e preço (o da colheita ou,
/// sem ele, o esperado). Custo parcial conta como pendência.
List<Pendency> pendenciesOf(CycleResult r) {
  final list = <Pendency>[];
  final withoutCost = r.operationsWithoutCost;
  if (withoutCost > 0) {
    list.add(Pendency(
      PendencyKind.cost,
      withoutCost == 1 ? 'Informe o custo de 1 operação' : 'Informe o custo de $withoutCost operações',
      r.totalCost == null
          ? 'Sem ele não há custo total, por hectare, por saca, lucro, lucratividade nem ponto de equilíbrio.'
          : 'O custo total está parcial: só soma o que já foi informado, e os números abaixo saem errados para menos.',
    ));
  }
  final noBags = r.harvestedBags == null;
  final noPrice = r.salePricePerBag == null;
  if (noBags && noPrice) {
    list.add(const Pendency(
      PendencyKind.harvest,
      'Lance a colheita e o preço da saca',
      'Dão a produtividade, o custo por saca, a receita, o lucro, a lucratividade e o ponto de equilíbrio.',
    ));
  } else if (noBags) {
    list.add(const Pendency(
      PendencyKind.harvest,
      'Lance as sacas colhidas',
      'Dão a produtividade, o custo por saca e a receita.',
    ));
  } else if (noPrice) {
    list.add(const Pendency(
      PendencyKind.price,
      'Informe o preço da saca',
      'Dá a receita, o lucro, a lucratividade e o ponto de equilíbrio.',
    ));
  }
  if (r.active && noBags && noPrice && r.expectedSalePricePerBag == null) {
    list.add(const Pendency(
      PendencyKind.expectedPrice,
      'Informe o preço esperado da saca',
      'Dá o ponto de equilíbrio antes da colheita.',
    ));
  }
  final area = r.areaHectares;
  if (area == null || area <= 0) {
    list.add(const Pendency(
      PendencyKind.area,
      'Informe a área do talhão',
      'Dá o custo por hectare, a produtividade e o ponto de equilíbrio.',
    ));
  }
  return list;
}
