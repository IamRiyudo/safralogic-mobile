import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final scope = AppScope.of(context);
      scope.agenda.start();
      scope.visits.start();
    }
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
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
      appBar: AppBar(title: const BrandTitle()),
      body: ListenableBuilder(
        listenable: Listenable.merge([agenda, scope.visits]),
        builder: (context, _) {
          final today = dateOnly(DateTime.now());
          final overdue = agenda.overdue;
          final forToday = [...overdue, ...agenda.today];
          final upcoming = agenda.upcoming;
          final visits = agenda.openVisits;
          final unsent = scope.visits.items;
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
            onRefresh: () async {
              await scope.visits.sync();
              await agenda.refresh();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                PageHeader(
                  title: 'Agendamento',
                  subtitle: fullDateLabel(DateTime.now()),
                ),
                const SizedBox(height: 24),
                SyncBanner(agenda: agenda),
                if (!failedWithoutData) ...[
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
                else if (agenda.hasData) ...[
                  if (unsent.isNotEmpty) ...[
                    SectionBlock(
                      title: 'Aguardando envio',
                      count: unsent.length,
                      child: Surface(
                        child: RowList(
                          children: [
                            for (final p in unsent)
                              PendingVisitTile(
                                localId: p.localId,
                                title: p.title,
                                subtitle:
                                    '${_place(agenda, p.fieldId)}, ${p.photos.length} ${pluralize(p.photos.length, 'foto', 'fotos')}',
                                status: p.statusLabel,
                                error: p.lastError,
                              ),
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
