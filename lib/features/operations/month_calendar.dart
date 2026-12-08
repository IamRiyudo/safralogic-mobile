import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import 'calendar_math.dart';

/// Texto lido pelo leitor de tela em cada dia: data, "hoje", contagem e seleção.
String dayCellLabel(
  DateTime day, {
  required int count,
  required bool isToday,
  required bool selected,
  int overdue = 0,
}) {
  return [
    '${weekdayNames[sundayIndex(day)]}, ${dayLong(day)}',
    if (isToday) 'hoje',
    count == 0 ? 'sem operações' : operationCountText(count),
    if (overdue > 0) overdue == 1 ? '1 atrasada' : '$overdue atrasadas',
    if (selected) 'selecionado',
  ].join(', ');
}

String _countLabel(int n) => n > 99 ? '99+' : '$n';

/// Largura a partir da qual o mês mostra as operações escritas dentro do dia,
/// como o calendário do web. 600 px é o fim da classe "compacta" do Material
/// (celular); abaixo dela só a contagem cabe na célula.
const calendarChipsMinWidth = 600.0;

/// Altura do dia quando ele mostra as operações (número + até 3 linhas).
const _richCellHeight = 104.0;

/// Uma operação escrita dentro do dia: ponto na cor do tipo, ícone de traço,
/// "hora talhão" e o visto quando já foi feita (o `conteudoEvento` do
/// calendário de operações do web).
class CalendarChip {
  const CalendarChip({
    required this.color,
    required this.icon,
    required this.text,
    required this.done,
  });

  final Color color;
  final IconData icon;
  final String text;
  final bool done;
}

/// Velocidade mínima, em px/s, para o deslize trocar o mês.
const _swipeSpeed = 250.0;

/// Calendário do mês (visão "Mês" do web, adaptada ao toque): semana de domingo
/// a sábado, setas de mês de 44 px, dia de 46 px de altura e a contagem de
/// operações escrita embaixo do número, nunca só uma cor. O dia selecionado é a
/// célula inteira da grade em verde (raio de botão do projeto), parte da grade e
/// não um objeto solto; hoje é o número em verde com a palavra "Hoje" embaixo.
/// Dia com operação atrasada leva um ícone de alerta antes da contagem, então o
/// atraso nunca depende só da cor.
/// Deslizar para o lado troca o mês; as setas seguem para quem prefere tocar.
/// Não guarda estado: quem usa controla o mês e o dia.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.selected,
    required this.today,
    required this.countOf,
    required this.onSelect,
    required this.onMonthChanged,
    this.overdueOf,
    this.chipsOf,
  });

  final DateTime month;
  final DateTime? selected;
  final DateTime today;
  final int Function(DateTime day) countOf;

  /// Quantas operações pendentes do dia já passaram do prazo; sem ela, nada é marcado.
  final int Function(DateTime day)? overdueOf;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onMonthChanged;

  /// As operações do dia, para escrever dentro da célula na tela larga; sem
  /// ela (ou no celular), o dia mostra só a contagem.
  final List<CalendarChip> Function(DateTime day)? chipsOf;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final chips = MediaQuery.sizeOf(context).width >= calendarChipsMinWidth ? chipsOf : null;
    final cells = monthCells(month);
    final showingToday = firstOfMonth(today) == firstOfMonth(month);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  tooltip: 'Mês anterior',
                  icon: const Icon(LucideIcons.chevronLeft, size: 20),
                  onPressed: () => onMonthChanged(addMonths(month, -1)),
                ),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    monthTitle(month),
                    textAlign: TextAlign.center,
                    style: texts.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  tooltip: 'Próximo mês',
                  icon: const Icon(LucideIcons.chevronRight, size: 20),
                  onPressed: () => onMonthChanged(addMonths(month, 1)),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Semantics(
                    label: weekdayNames[i],
                    excludeSemantics: true,
                    child: SizedBox(
                      height: 28,
                      child: Center(
                        child: Text(
                          weekdayInitials[i],
                          style: texts.bodySmall?.copyWith(
                            color: AppColors.textoSecundario,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (details) {
            final speed = details.primaryVelocity ?? 0;
            if (speed.abs() < _swipeSpeed) return;
            onMonthChanged(addMonths(month, speed < 0 ? 1 : -1));
          },
          child: AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 160),
            switchInCurve: Curves.easeOut,
            child: Padding(
              key: ValueKey(firstOfMonth(month)),
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
              child: Column(
                children: [
                  for (var w = 0; w < cells.length ~/ 7; w++)
                    Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: _DayCell(
                              day: cells[w * 7 + c],
                              today: today,
                              selected: selected,
                              countOf: countOf,
                              overdueOf: overdueOf,
                              chipsOf: chips,
                              onSelect: onSelect,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (!showingToday || (selected != null && !sameDay(selected!, today)))
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => onSelect(dateOnly(today)),
                icon: const Icon(LucideIcons.calendarCheck, size: 16),
                label: const Text('Ir para hoje'),
              ),
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.countOf,
    required this.onSelect,
    this.overdueOf,
    this.chipsOf,
  });

  final DateTime? day;
  final DateTime today;
  final DateTime? selected;
  final int Function(DateTime) countOf;
  final int Function(DateTime)? overdueOf;
  final List<CalendarChip> Function(DateTime)? chipsOf;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final d = day;
    final rich = chipsOf;
    if (d == null) return SizedBox(height: rich == null ? 46 : _richCellHeight + 2);
    if (rich != null) {
      return _RichDayCell(
        day: d,
        today: today,
        selected: selected,
        chips: rich(d),
        overdue: overdueOf?.call(d) ?? 0,
        onSelect: onSelect,
      );
    }
    final isToday = sameDay(d, today);
    final isSelected = selected != null && sameDay(d, selected!);
    final count = countOf(d);
    final overdue = overdueOf?.call(d) ?? 0;
    final radius = BorderRadius.circular(AppRadii.button);
    // Sobre o verde cheio tudo é branco (5,48:1 sobre `marca`); fora dele, o
    // número de hoje é verde e o resto segue o texto do sistema.
    final numberColor = isSelected
        ? Colors.white
        : isToday
            ? AppColors.marca
            : AppColors.texto;
    final infoColor = isSelected
        ? Colors.white
        : overdue > 0
            ? AppColors.alertaForte
            : isToday
                ? AppColors.marca
                : AppColors.marcaEscura;
    final infoStyle = TextStyle(
      fontSize: 11,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: infoColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      button: true,
      selected: isSelected,
      label: dayCellLabel(d, count: count, isToday: isToday, selected: false, overdue: overdue),
      excludeSemantics: true,
      child: MediaQuery(
        // Fonte grande não pode estourar a célula de 46 px.
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              borderRadius: radius,
              color: isSelected ? AppColors.marca : Colors.transparent,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                borderRadius: radius,
                highlightColor: isSelected ? const Color(0x29FFFFFF) : AppColors.marcaClara,
                splashFactory: NoSplash.splashFactory,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(dateOnly(d));
                },
                child: SizedBox(
                  height: 44,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${d.day}',
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: isToday || isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: numberColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      SizedBox(
                        height: 14,
                        child: count > 0
                            // scaleDown: "alerta + 99+" em 320 px encolhe em vez de estourar.
                            ? FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (overdue > 0) ...[
                                      Icon(LucideIcons.triangleAlert, size: 10, color: infoColor),
                                      const SizedBox(width: 2),
                                    ],
                                    Text(_countLabel(count), style: infoStyle),
                                  ],
                                ),
                              )
                            : isToday
                                ? Text('Hoje', style: infoStyle)
                                : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O dia na tela larga: o número no alto e as operações escritas embaixo,
/// até 3; passando disso, 2 e "+N". O dia selecionado ganha fundo verde-claro
/// e borda verde (o verde cheio do celular apagaria as linhas). Tocar no dia
/// mostra a lista dele embaixo do calendário, como no celular.
class _RichDayCell extends StatelessWidget {
  const _RichDayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.chips,
    required this.overdue,
    required this.onSelect,
  });

  final DateTime day;
  final DateTime today;
  final DateTime? selected;
  final List<CalendarChip> chips;
  final int overdue;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final isToday = sameDay(day, today);
    final isSelected = selected != null && sameDay(day, selected!);
    final radius = BorderRadius.circular(AppRadii.button);
    final shown = chips.length > 3 ? chips.take(2).toList() : chips;
    final hidden = chips.length - shown.length;
    return Semantics(
      button: true,
      selected: isSelected,
      label: dayCellLabel(day, count: chips.length, isToday: isToday, selected: false, overdue: overdue),
      excludeSemantics: true,
      child: MediaQuery(
        // Fonte grande não pode estourar a célula de altura fixa.
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: Material(
            color: isSelected ? AppColors.marcaClara : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: isSelected ? AppColors.marca : AppColors.divisoria,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: radius,
              highlightColor: AppColors.marcaClara,
              splashFactory: NoSplash.splashFactory,
              onTap: () {
                HapticFeedback.selectionClick();
                onSelect(dateOnly(day));
              },
              child: SizedBox(
                height: _richCellHeight,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _DayNumber(day: day.day, isToday: isToday),
                          const Spacer(),
                          if (overdue > 0)
                            const Icon(LucideIcons.triangleAlert, size: 12, color: AppColors.alertaForte),
                        ],
                      ),
                      const SizedBox(height: 2),
                      for (final c in shown) ...[
                        _ChipLine(chip: c),
                        const SizedBox(height: 2),
                      ],
                      if (hidden > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            '+$hidden',
                            style: const TextStyle(
                              fontSize: 11,
                              height: 16 / 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.marcaEscura,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Número do dia; hoje é o número branco num quadrado verde, como no web.
class _DayNumber extends StatelessWidget {
  const _DayNumber({required this.day, required this.isToday});

  final int day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 22,
      alignment: Alignment.center,
      decoration: isToday
          ? BoxDecoration(color: AppColors.marca, borderRadius: BorderRadius.circular(6))
          : null,
      child: Text(
        '$day',
        style: TextStyle(
          fontSize: 13,
          height: 1,
          fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
          color: isToday ? Colors.white : AppColors.texto,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Uma linha de operação dentro do dia (fundo branco, borda fina).
class _ChipLine extends StatelessWidget {
  const _ChipLine({required this.chip});

  final CalendarChip chip;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: AppColors.cartao,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.divisoria),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: chip.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Icon(chip.icon, size: 11, color: AppColors.textoSecundario),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              chip.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: chip.done ? AppColors.textoSecundario : AppColors.texto,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (chip.done) ...[
            const SizedBox(width: 2),
            const Icon(LucideIcons.check, size: 11, color: AppColors.sucessoForte),
          ],
        ],
      ),
    );
  }
}

/// Faixa da semana no topo da Agenda: os 7 dias de domingo a sábado, cada um
/// com o número, a contagem de operações e o aro em hoje. Tocar num dia abre o
/// mês naquele dia.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.today,
    required this.countOf,
    required this.onSelect,
  });

  final DateTime today;
  final int Function(DateTime day) countOf;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final days = weekOf(today);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Semantics(
                    label: weekdayNames[i],
                    excludeSemantics: true,
                    child: Center(
                      child: Text(
                        weekdayInitials[i],
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textoSecundario,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              for (final d in days)
                Expanded(
                  child: _DayCell(
                    day: d,
                    today: today,
                    selected: null,
                    countOf: countOf,
                    onSelect: onSelect,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
