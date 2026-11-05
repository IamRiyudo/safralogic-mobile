import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../agenda/agenda_controller.dart';
import '../agenda/agenda_widgets.dart';
import '../agenda/models.dart';
import '../agenda/operation_detail_page.dart';
import '../visit/visit_detail_page.dart';
import '../visit/visit_form_page.dart';

/// Agenda do dia: operações atrasadas, de hoje e dos próximos dias, e as
/// visitas em aberto. Abre com os dados guardados e atualiza quando há sinal.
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

  Future<void> _sair() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair do app?'),
        content: Text(AppScope.of(context).visits.isEmpty
            ? 'Os dados guardados neste aparelho serão apagados.'
            : 'Há ${AppScope.of(context).visits.items.length} visita(s) ainda não enviada(s). '
                'Se sair agora, elas serão perdidas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sair')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    final scope = AppScope.of(context);
    await scope.visits.clear();
    await scope.agenda.clear();
    await scope.auth.logout();
  }

  void _abrir(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  String _ondeFica(AgendaController agenda, int fieldId) {
    final field = agenda.field(fieldId);
    if (field == null) return 'Talhão $fieldId';
    final farm = agenda.farm(field.farmId);
    return farm == null ? field.identification : '${field.identification} · ${farm.name}';
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final user = scope.auth.user;
    final agenda = scope.agenda;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda do dia'),
        actions: [
          IconButton(tooltip: 'Sair', icon: const Icon(Icons.logout), onPressed: _sair),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([agenda, scope.visits]),
        builder: (context, _) {
          Widget opTile(Operation o, {bool showDay = false}) => OperationTile(
                operation: o,
                subtitle: _ondeFica(agenda, o.fieldId),
                showDay: showDay,
                onTap: () => _abrir(OperationDetailPage(operation: o)),
              );

          final today = agenda.today;
          final overdue = agenda.overdue;
          final upcoming = agenda.upcoming;
          final visits = agenda.openVisits;

          final pendentes = scope.visits.items;

          return RefreshIndicator(
            onRefresh: () async {
              await scope.visits.sync();
              await agenda.refresh();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Text(
                  'Olá, ${user?.firstName ?? ''}',
                  style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(formatDayLabel(DateTime.now()), style: textTheme.bodyMedium),
                const SizedBox(height: 16),
                SyncBanner(agenda: agenda),
                if (!agenda.hasData && agenda.sync == SyncState.syncing)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (pendentes.isNotEmpty) ...[
                  SectionTitle('Aguardando envio', count: pendentes.length),
                  for (final p in pendentes) ...[
                    PendingVisitTile(
                      title: p.title,
                      subtitle: '${_ondeFica(agenda, p.fieldId)} · ${p.photos.length} foto(s)',
                      status: p.statusLabel,
                      error: p.lastError,
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
                if (agenda.hasData) ...[
                  if (overdue.isNotEmpty) ...[
                    SectionTitle('Atrasadas', count: overdue.length),
                    for (final o in overdue) ...[opTile(o, showDay: true), const SizedBox(height: 8)],
                  ],
                  SectionTitle('Hoje', count: today.length),
                  if (today.isEmpty) const EmptyHint('Nenhuma operação marcada para hoje.'),
                  for (final o in today) ...[opTile(o), const SizedBox(height: 8)],
                  SectionTitle('Próximos 7 dias', count: upcoming.length),
                  if (upcoming.isEmpty) const EmptyHint('Nada marcado para os próximos dias.'),
                  for (final o in upcoming) ...[opTile(o, showDay: true), const SizedBox(height: 8)],
                  SectionTitle('Visitas em aberto', count: visits.length),
                  if (visits.isEmpty) const EmptyHint('Nenhuma visita em aberto.'),
                  for (final v in visits) ...[
                    VisitTile(
                      visit: v,
                      subtitle: _ondeFica(agenda, v.fieldId),
                      onTap: () => _abrir(VisitDetailPage(visit: v)),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
