import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import 'calendar_math.dart';

/// Texto lido pelo leitor de tela em cada dia: data, "hoje", contagem e seleção.
String dayCellLabel(DateTime day, {required int count, required bool isToday, required bool selected}) {
  return [
    '${weekdayNames[sundayIndex(day)]}, ${dayLong(day)}',
    if (isToday) 'hoje',
    count == 0 ? 'sem operações' : operationCountText(count),
    if (selected) 'selecionado',
  ].join(', ');
}

String _countLabel(int n) => n > 99 ? '99+' : '$n';

/// Velocidade mínima, em px/s, para o deslize trocar o mês.
const _swipeSpeed = 250.0;

/// Calendário do mês (visão "Mês" do web, adaptada ao toque): semana de domingo
/// a sábado, setas de mês de 44 px, dia de 48 px de altura e a contagem de
/// operações escrita embaixo do número, nunca só uma cor. O dia selecionado é um
/// círculo verde cheio e hoje é só um aro, para os dois nunca se confundirem.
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
  });

  final DateTime month;
  final DateTime? selected;
  final DateTime today;
  final int Function(DateTime day) countOf;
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
                      height: 32,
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
              padding: const EdgeInsets.all(4),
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
              child: TextButton.icon(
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
  });

  final DateTime? day;
  final DateTime today;
  final DateTime? selected;
  final int Function(DateTime) countOf;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final d = day;
    if (d == null) return const SizedBox(height: 48);
    final isToday = sameDay(d, today);
    final isSelected = selected != null && sameDay(d, selected!);
    final count = countOf(d);
    final radius = BorderRadius.circular(AppRadii.button);
    return Semantics(
      button: true,
      selected: isSelected,
      label: dayCellLabel(d, count: count, isToday: isToday, selected: false),
      excludeSemantics: true,
      child: MediaQuery(
        // Fonte grande não pode estourar a célula de 48 px.
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: radius,
              highlightColor: AppColors.marcaClara,
              splashFactory: NoSplash.splashFactory,
              onTap: () {
                HapticFeedback.selectionClick();
                onSelect(dateOnly(d));
              },
              child: SizedBox(
                height: 46,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 120),
                      curve: Curves.easeOut,
                      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? AppColors.marca : Colors.transparent,
                        border: Border.all(
                          color: isToday ? AppColors.marca : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        '${d.day}',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: isToday || isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? Colors.white : AppColors.texto,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 13,
                      child: count == 0
                          ? null
                          : Text(
                              _countLabel(count),
                              style: const TextStyle(
                                fontSize: 11,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                color: AppColors.marcaEscura,
                                fontFeatures: [FontFeature.tabularFigures()],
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
