import '../../cycles/cycle_models.dart';
import '../../operations/operation_draft.dart';

/// O servidor recusa janela maior que 366 dias.
const _maxWindowDays = 366;

/// Safra que a aba mostra: a em andamento; senão a mais recente. Sem safra, nulo.
Cycle? chooseSeason(List<Cycle> cycles) {
  if (cycles.isEmpty) return null;
  for (final c in cycles) {
    if (c.active) return c;
  }
  return ([
    ...cycles,
  ]..sort((a, b) => b.startDate.compareTo(a.startDate))).first;
}

/// A safra que veio antes da escolhida: a de início mais próximo, anterior ao dela.
Cycle? previousSeason(List<Cycle> cycles, Cycle season) {
  final earlier = [
    for (final c in cycles)
      if (c.id != season.id && c.startDate.isBefore(season.startDate)) c,
  ]..sort((a, b) => b.startDate.compareTo(a.startDate));
  return earlier.firstOrNull;
}

/// Período que o satélite lê para a safra: do início ao fim (ou hoje). Passando de
/// 366 dias, começa 366 dias antes do fim. Datas no formato `AAAA-MM-DD` do pedido.
({String from, String to}) seasonPeriod(
  Cycle season, {
  required DateTime today,
}) {
  final end = season.endDate ?? today;
  final limit = DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).subtract(const Duration(days: _maxWindowDays));
  final start = season.startDate;
  final from = DateTime.utc(start.year, start.month, start.day).isBefore(limit)
      ? limit
      : start;
  return (
    from: OperationDraft.dateParam(from),
    to: OperationDraft.dateParam(end),
  );
}
