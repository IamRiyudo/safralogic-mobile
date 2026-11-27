/// Formatação de datas em português, sem depender de pacote extra.
const _diasSemana = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];
const _diasCurtos = ['seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.', 'dom.'];
const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

String _dois(int n) => n.toString().padLeft(2, '0');

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// "05/11/2026"
String formatDate(DateTime d) => '${_dois(d.day)}/${_dois(d.month)}/${d.year}';

/// "14:32"
String formatTime(DateTime d) => '${_dois(d.hour)}:${_dois(d.minute)}';

/// "qui., 05/11": o dia da semana abreviado e dia/mês, para linha de previsão.
String formatShortDay(DateTime d) => '${_diasCurtos[d.weekday - 1]}, ${_dois(d.day)}/${_dois(d.month)}';

/// "05/11 às 14:32"
String formatDateTime(DateTime d) =>
    '${_dois(d.day)}/${_dois(d.month)} às ${_dois(d.hour)}:${_dois(d.minute)}';

/// Troca data técnica (2026-11-02, com ou sem hora) por 02/11/2026 num texto
/// que veio pronto do servidor. O resto do texto não muda.
String localizeDates(String text) => text.replaceAllMapped(
  RegExp(r'(?<![\d-])(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}:\d{2})(?::\d{2}(?:\.\d+)?)?)?(?![\d-])'),
  (m) => '${m[3]}/${m[2]}/${m[1]}${m[4] == null ? '' : ' ${m[4]}'}',
);

/// "quinta, 5 nov"
String formatDayLabel(DateTime d) =>
    '${_diasSemana[d.weekday - 1]}, ${d.day} ${_meses[d.month - 1]}';

/// "Hoje", "Amanhã", "Ontem" ou "quinta, 5 nov".
String relativeDay(DateTime d, {DateTime? now}) {
  final hoje = dateOnly(now ?? DateTime.now());
  final diff = dateOnly(d).difference(hoje).inDays;
  return switch (diff) {
    0 => 'Hoje',
    1 => 'Amanhã',
    -1 => 'Ontem',
    _ => formatDayLabel(d),
  };
}

/// "07:30:00" -> "07:30"
String? shortTime(String? time) =>
    time == null || time.length < 5 ? time : time.substring(0, 5);

/// 12.5 -> "12,5"; 10 -> "10"; 2.25 -> "2,25"
String formatNumber(num? n) {
  if (n == null) return '-';
  final parts = n.abs().toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => '.',
  );
  final decimals = parts[1].replaceAll(RegExp(r'0+$'), '');
  final sign = n < 0 ? '-' : '';
  return decimals.isEmpty ? '$sign$whole' : '$sign$whole,$decimals';
}

/// 12.3456, 2 -> "12,35"; 1234.5, 2 -> "1.234,50" (casas fixas, vírgula decimal).
String formatFixed(num n, int places) {
  final parts = n.abs().toStringAsFixed(places).split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');
  final sign = n < 0 && double.parse(n.abs().toStringAsFixed(places)) != 0 ? '-' : '';
  return parts.length == 1 ? '$sign$whole' : '$sign$whole,${parts[1]}';
}

/// 1234.5 -> "R$ 1.234,50"
String formatMoney(num n) {
  final text = formatFixed(n, 2);
  return text.startsWith('-') ? '-R\$ ${text.substring(1)}' : 'R\$ $text';
}
