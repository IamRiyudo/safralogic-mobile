import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/surface.dart';
import '../agenda/agenda_widgets.dart';
import '../agenda/models.dart';
import 'calendar_math.dart';
import 'month_calendar.dart';

/// Visão "Mês" do Agendamento: o calendário numa caixa e, embaixo, as
/// operações do dia tocado, com "Agendar neste dia" (o clique no dia vazio do
/// web). Tocar numa operação abre o detalhe, onde ficam editar, reagendar e excluir.
class AgendaMonthView extends StatelessWidget {
  const AgendaMonthView({
    super.key,
    required this.month,
    required this.selected,
    required this.today,
    required this.operations,
    required this.placeOf,
    required this.onSelect,
    required this.onMonthChanged,
    required this.onOpen,
    required this.onSchedule,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime today;

  /// Todas as operações, pendentes e concluídas.
  final List<Operation> operations;
  final String Function(int fieldId) placeOf;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<Operation> onOpen;
  final ValueChanged<DateTime> onSchedule;

  List<Operation> _on(DateTime day) =>
      operations.where((o) => sameDay(o.date, day)).toList()
        ..sort((a, b) => (a.time ?? '').compareTo(b.time ?? ''));

  @override
  Widget build(BuildContext context) {
    final counts = <DateTime, int>{};
    for (final o in operations) {
      final k = DateTime(o.date.year, o.date.month, o.date.day);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final dayOps = _on(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Surface(
          child: MonthCalendar(
            month: month,
            selected: selected,
            today: today,
            countOf: (d) => counts[DateTime(d.year, d.month, d.day)] ?? 0,
            onSelect: onSelect,
            onMonthChanged: onMonthChanged,
          ),
        ),
        const SizedBox(height: 32),
        SectionBlock(
          title: selectedDayTitle(selected, today),
          count: dayOps.length,
          child: Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dayOps.isEmpty)
                  const EmptyHint('Nenhuma operação neste dia.')
                else
                  for (var i = 0; i < dayOps.length; i++) ...[
                    if (i > 0) const Divider(),
                    OperationRow(
                      operation: dayOps[i],
                      place: placeOf(dayOps[i].fieldId),
                      today: today,
                      showDeadline: false,
                      onTap: () => onOpen(dayOps[i]),
                    ),
                  ],
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton.icon(
                    onPressed: () => onSchedule(selected),
                    icon: const Icon(LucideIcons.calendarPlus, size: 18),
                    label: const Text('Agendar neste dia'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
