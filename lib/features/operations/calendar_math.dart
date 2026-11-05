import '../../core/format.dart';

const monthNames = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];

const weekdayNames = [
  'domingo', 'segunda-feira', 'terça-feira', 'quarta-feira',
  'quinta-feira', 'sexta-feira', 'sábado',
];

/// Inicial de cada dia, de domingo a sábado (o FullCalendar `pt-br` do web
/// começa a semana no domingo).
const weekdayInitials = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];

/// Posição do dia na semana que começa no domingo: domingo 0, sábado 6.
int sundayIndex(DateTime d) => d.weekday % 7;

DateTime firstOfMonth(DateTime d) => DateTime(d.year, d.month);

DateTime addMonths(DateTime month, int delta) => DateTime(month.year, month.month + delta);

int daysInMonth(DateTime month) => DateTime(month.year, month.month + 1, 0).day;

/// Células da grade do mês, em semanas de 7: `null` completa a primeira e a
/// última semana (sem semana fixa de 6 linhas, como `fixedWeekCount={false}`).
List<DateTime?> monthCells(DateTime month) {
  final first = firstOfMonth(month);
  final cells = <DateTime?>[
    for (var i = 0; i < sundayIndex(first); i++) null,
    for (var d = 1; d <= daysInMonth(first); d++) DateTime(first.year, first.month, d),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

/// Os 7 dias da semana de [day], de domingo a sábado.
List<DateTime> weekOf(DateTime day) {
  final sunday = DateTime(day.year, day.month, day.day - sundayIndex(day));
  return [for (var i = 0; i < 7; i++) DateTime(sunday.year, sunday.month, sunday.day + i)];
}

/// "Novembro de 2026".
String monthTitle(DateTime month) {
  final name = monthNames[month.month - 1];
  return '${name[0].toUpperCase()}${name.substring(1)} de ${month.year}';
}

/// "5 de novembro", para leitor de tela e títulos.
String dayLong(DateTime d) => '${d.day} de ${monthNames[d.month - 1]}';

bool sameDay(DateTime a, DateTime b) => dateOnly(a) == dateOnly(b);

/// "1 operação" ou "3 operações".
String operationCountText(int n) => n == 1 ? '1 operação' : '$n operações';

/// "Hoje, 5 de novembro" ou "Quinta-feira, 5 de novembro".
String selectedDayTitle(DateTime d, DateTime today) {
  if (sameDay(d, today)) return 'Hoje, ${dayLong(d)}';
  final w = weekdayNames[sundayIndex(d)];
  return '${w[0].toUpperCase()}${w.substring(1)}, ${dayLong(d)}';
}
