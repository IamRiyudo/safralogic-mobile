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
  });

  final DateTime month;
  final DateTime? selected;
  final DateTime today;
  final int Function(DateTime day) countOf;

  /// Quantas operações pendentes do dia já passaram do prazo; sem ela, nada é marcado.
  final int Function(DateTime day)? overdueOf;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onMonthChanged;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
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
  });

  final DateTime? day;
  final DateTime today;
  final DateTime? selected;
  final int Function(DateTime) countOf;
  final int Function(DateTime)? overdueOf;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final d = day;
    if (d == null) return const SizedBox(height: 46);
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
