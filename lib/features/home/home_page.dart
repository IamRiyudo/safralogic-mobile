import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../alerts/alerts_bell.dart';
import '../../core/db/app_database.dart' show OutboxKinds;
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/surface.dart';
import '../agenda/agenda_controller.dart';
import '../agenda/agenda_widgets.dart';
import '../agenda/operation_detail_page.dart';
import '../agenda/sync_job_tile.dart';
import '../operations/agenda_month_view.dart';
import '../operations/calendar_math.dart';
import '../operations/month_calendar.dart';
import '../operations/operation_form_page.dart';
import '../operations/view_switch.dart';
import '../visit/visit_detail_page.dart';
import '../visit/visit_form_page.dart';

/// Agendamento: resumo do dia, o que fazer hoje (com as atrasadas), os
/// próximos 7 dias por dia e as visitas em aberto. Abre com os dados guardados
/// no aparelho e atualiza quando há sinal.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _started = false;
  bool _monthView = false;
  DateTime _selected = dateOnly(DateTime.now());
  DateTime _month = firstOfMonth(DateTime.now());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final scope = AppScope.of(context);
      scope.agenda.start();
      scope.pending.start();
      scope.coordinator?.start();
      scope.alerts?.start();
    }
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _schedule([DateTime? day]) {
    _open(OperationFormPage(initialDate: day));
  }

  void _select(DateTime day) {
    setState(() {
      _selected = dateOnly(day);
      _month = firstOfMonth(day);
    });
  }

  /// "Talhão, Fazenda": dois dados separados por vírgula, sem ponto médio.
  String _place(AgendaController agenda, int fieldId) {
    final field = agenda.field(fieldId);
    if (field == null) return 'Talhão $fieldId';
    final farm = agenda.farm(field.farmId);
    return farm == null
        ? field.identification
        : '${field.identification}, ${farm.name}';
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final agenda = scope.agenda;

    return Scaffold(
      appBar: AppBar(title: const BrandTitle(), actions: const [AlertsBell()]),
      body: ListenableBuilder(
        listenable: Listenable.merge([agenda, scope.pending]),
        builder: (context, _) {
          final today = dateOnly(DateTime.now());
          final overdue = agenda.overdue;
          final forToday = [...overdue, ...agenda.today];
          final upcoming = agenda.upcoming;
          // O envio é automático: o pedido que só espera não ganha seção. Só o que
          // parou (recusa ou conflito) precisa da pessoa e aparece em "Envio parado".
          final waiting = [for (final p in scope.pending.items) if (p.stopped) p];
          // A visita nova que parou aparece só em "Envio parado"; a que espera, na lista.
          final hidden = {for (final p in waiting) if (p.isVisitUpload && p.kind == OutboxKinds.create) ...p.ids};
          final visits = agenda.openVisits.where((v) => !hidden.contains(v.id)).toList();
          final loading =
              !agenda.hasData &&
              (agenda.sync == SyncState.syncing ||
                  agenda.sync == SyncState.idle);
          final failedWithoutData = !agenda.hasData && !loading;
          final noOperations =
              agenda.hasData && agenda.snapshot!.operations.isEmpty;
          final pendingTotal = agenda.hasData
              ? agenda.snapshot!.operations.where((o) => o.pending).length
              : null;

          return RefreshIndicator(
            color: AppColors.marca,
            onRefresh: agenda.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const PageHeader(title: 'Agendamento'),
                const SizedBox(height: 24),
                Surface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ViewSwitch(
                        monthSelected: _monthView,
                        onChanged: (month) => setState(() => _monthView = month),
                      ),
                      // No Mês, a ação principal é "Agendar neste dia", junto do dia.
                      if (!_monthView) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _schedule(null),
                          icon: const Icon(LucideIcons.calendarPlus, size: 18),
                          label: const Text('Agendar operação'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SyncBanner(agenda: agenda),
                // No Mês, o calendário vem primeiro: é por ele que a pessoa veio.
                if (!failedWithoutData && !_monthView) ...[
                  AgendaSummary(
                    forToday: agenda.hasData ? forToday.length : null,
                    next7Days: agenda.hasData ? upcoming.length : null,
                    overdue: agenda.hasData ? overdue.length : null,
                    pending: pendingTotal,
                  ),
                  const SizedBox(height: 24),
                ],
                if (loading)
                  const Skeleton(height: 256, radius: AppRadii.surface)
                else if (agenda.hasData && _monthView)
                  AgendaMonthView(
                    month: _month,
                    selected: _selected,
                    today: today,
                    operations: agenda.snapshot!.operations,
                    placeOf: (id) => _place(agenda, id),
                    fieldNameOf: (id) => agenda.field(id)?.identification ?? 'Talhão $id',
                    onSelect: _select,
                    onMonthChanged: (m) => setState(() => _month = m),
                    onOpen: (o) => _open(OperationDetailPage(operation: o)),
                    onSchedule: _schedule,
                  )
                else if (agenda.hasData) ...[
                  SectionBlock(
                    title: 'Esta semana',
                    child: Surface(
                      child: WeekStrip(
                        today: today,
                        countOf: (d) => agenda.snapshot!.operations
                            .where((o) => sameDay(o.date, d))
                            .length,
                        onSelect: (d) => setState(() {
                          _monthView = true;
                          _select(d);
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (scope.database?.recoveredFromLostKey.value ?? false) ...[
                    const AppAlert(
                      message: 'Os dados deste aparelho não abriram e foram baixados de novo. '
                          'O que ainda não tinha subido não pôde ser recuperado.',
                    ),
                    const SizedBox(height: 32),
                  ],
                  if (waiting.isNotEmpty) ...[
                    SectionBlock(
                      title: 'Envio parado',
                      count: waiting.length,
                      child: Surface(
                        child: RowList(
                          children: [
                            for (final p in waiting)
                              if (p.isVisitUpload)
                                PendingVisitTile(
                                  item: p,
                                  subtitle:
                                      '${_place(agenda, p.data['fieldId'] as int? ?? 0)}, ${p.photoCount} ${pluralize(p.photoCount, 'foto', 'fotos')}',
                                )
                              else
                                SyncJobTile(item: p),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                  if (noOperations)
                    const Surface(
                      child: EmptyState(
                        icon: LucideIcons.calendarDays,
                        title: 'Nenhuma operação agendada',
                        message: 'As operações marcadas no sistema aparecem aqui, com dia e hora.',
                      ),
                    )
                  else ...[
                    SectionBlock(
                      title: 'Hoje',
                      count: forToday.length,
                      child: Surface(
                        child: forToday.isEmpty
                            ? const EmptyHint('Nada para hoje.')
                            : RowList(
                                children: [
                                  for (final o in forToday)
                                    OperationRow(
                                      operation: o,
                                      place: _place(agenda, o.fieldId),
                                      today: today,
                                      onTap: () => _open(
                                        OperationDetailPage(operation: o),
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    SectionBlock(
                      title: 'Próximos 7 dias',
                      count: upcoming.length,
                      child: Surface(
                        child: upcoming.isEmpty
                            ? const EmptyHint('Nada nos próximos 7 dias.')
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < upcoming.length; i++) ...[
                                    if (i > 0) const Divider(),
                                    if (i == 0 ||
                                        upcoming[i].date !=
                                            upcoming[i - 1].date) ...[
                                      GroupHeader(dayHeading(upcoming[i].date)),
                                      const Divider(),
                                    ],
                                    OperationRow(
                                      operation: upcoming[i],
                                      place: _place(
                                        agenda,
                                        upcoming[i].fieldId,
                                      ),
                                      today: today,
                                      showDeadline: false,
                                      onTap: () => _open(
                                        OperationDetailPage(
                                          operation: upcoming[i],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  SectionBlock(
                    title: 'Visitas em aberto',
                    count: visits.length,
                    child: Surface(
                      child: visits.isEmpty
                          ? const EmptyHint('Nenhuma visita em aberto.')
                          : RowList(
                              children: [
                                for (final v in visits)
                                  VisitRow(
                                    visit: v,
                                    place: _place(agenda, v.fieldId),
                                    onTap: () =>
                                        _open(VisitDetailPage(visit: v)),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
