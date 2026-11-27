import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../alerts/alerts_bell.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../agenda/agenda_controller.dart';
import '../agenda/agenda_repository.dart';
import '../agenda/models.dart';
import 'field_form_page.dart';
import 'field_page.dart';
import 'field_situation.dart';

/// Todos os talhões do agrônomo, por fazenda, com busca. Quem tem operação
/// atrasada vem primeiro dentro da fazenda.
class FieldsPage extends StatefulWidget {
  const FieldsPage({super.key});

  @override
  State<FieldsPage> createState() => _FieldsPageState();
}

class _FieldsPageState extends State<FieldsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Field f, String farmName, String query) {
    if (query.isEmpty) return true;
    final haystack = '${f.identification} $farmName ${f.currentCrop ?? ''}'
        .toLowerCase();
    return haystack.contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final agenda = scope.agenda;

    return Scaffold(
      appBar: AppBar(title: const BrandTitle(), actions: const [AlertsBell()]),
      body: ListenableBuilder(
        listenable: Listenable.merge([agenda, scope.pending, _search]),
        builder: (context, _) {
          final snap = agenda.snapshot;
          final query = _search.text.trim().toLowerCase();

          return RefreshIndicator(
            onRefresh: agenda.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const PageHeader(title: 'Talhões'),
                const SizedBox(height: 24),
                if (snap == null)
                  _withoutData(agenda)
                else ...[
                  if (agenda.sync == SyncState.offline ||
                      agenda.sync == SyncState.error) ...[
                    _syncAlert(agenda),
                    const SizedBox(height: 16),
                  ],
                  _content(context, scope, snap, query),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// Ainda sem nenhum dado salvo: esqueleto enquanto baixa, erro com nova tentativa depois.
  Widget _withoutData(AgendaController agenda) {
    if (agenda.sync == SyncState.syncing || agenda.sync == SyncState.idle) {
      return const Surface(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Skeleton(height: 44),
            SizedBox(height: 16),
            Skeleton(height: 64),
            SizedBox(height: 12),
            Skeleton(height: 64),
            SizedBox(height: 12),
            Skeleton(height: 64),
          ],
        ),
      );
    }
    return AppAlert(
      message: agenda.sync == SyncState.offline
          ? 'Sem sinal e sem dados salvos ainda. Conecte-se à internet para baixar os talhões.'
          : 'Não deu para carregar os talhões.',
      actionLabel: 'Tentar de novo',
      onAction: agenda.refresh,
    );
  }

  Widget _syncAlert(AgendaController agenda) {
    final synced = agenda.snapshot?.syncedAt;
    final since = synced == null ? '' : ' de ${formatDateTime(synced)}';
    return AppAlert(
      kind: AlertKind.warning,
      icon: agenda.sync == SyncState.offline ? LucideIcons.cloudOff : null,
      message: agenda.sync == SyncState.offline
          ? 'Sem sinal. Mostrando dados salvos$since.'
          : 'Não foi possível atualizar. Mostrando dados salvos$since.',
      actionLabel: 'Tentar de novo',
      onAction: agenda.refresh,
    );
  }

  Widget _content(
    BuildContext context,
    AppScope scope,
    AgendaSnapshot snap,
    String query,
  ) {
    final farms = {for (final f in snap.farms) f.id: f};

    if (snap.fields.isEmpty) {
      return Surface(
        child: EmptyState(
          icon: LucideIcons.landPlot,
          title: 'Nenhum talhão cadastrado',
          message:
              'O talhão é onde tudo acontece: visitas, operações, laudos e safras.',
          action: FilledButton(
            onPressed: () => openFieldForm(context),
            child: const Text('Cadastrar talhão'),
          ),
        ),
      );
    }

    // Um grupo por fazenda, em ordem de nome; talhão sem fazenda conhecida vai ao fim.
    final groups = <({String title, List<_FieldEntry> entries})>[];
    final ids = [...farms.keys]
      ..sort((a, b) => farms[a]!.name.compareTo(farms[b]!.name));
    for (final id in [...ids, null]) {
      final farm = id == null ? null : farms[id];
      final owned = snap.fields.where(
        (f) => id == null ? !farms.containsKey(f.farmId) : f.farmId == id,
      );
      final entries =
          [
            for (final f in owned)
              if (_matches(f, farm?.name ?? '', query))
                _FieldEntry(
                  f,
                  FieldSituation(
                    snap.operations.where((o) => o.fieldId == f.id),
                  ),
                ),
          ]..sort((a, b) {
            final late = b.situation.overdue.compareTo(a.situation.overdue);
            return late != 0
                ? late
                : a.field.identification.compareTo(b.field.identification);
          });
      if (entries.isEmpty) continue;
      final place = farm?.place ?? '';
      groups.add((
        title: farm == null
            ? 'Sem fazenda'
            : (place.isEmpty ? farm.name : '${farm.name}, $place'),
        entries: entries,
      ));
    }

    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('Buscar talhão'),
                AppTextField(
                  controller: _search,
                  hint: 'Talhão, fazenda ou cultura',
                  textInputAction: TextInputAction.search,
                ),
                // A contagem só aparece quando ajuda a decidir: junto da busca.
                if (query.isNotEmpty && groups.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${groups.fold<int>(0, (n, g) => n + g.entries.length)} de ${snap.fields.length} talhões',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => openFieldForm(context),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Novo talhão'),
                ),
              ],
            ),
          ),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: EmptyState(
                icon: LucideIcons.searchX,
                title: 'Nada encontrado para “${_search.text.trim()}”',
                message:
                    'Busque pelo nome do talhão, da fazenda ou pela cultura.',
                action: OutlinedButton(
                  onPressed: _search.clear,
                  child: const Text('Limpar busca'),
                ),
              ),
            )
          else
            for (final g in groups) ...[
              GroupHeader(g.title),
              const Divider(),
              RowList(
                children: [for (final e in g.entries) _row(context, scope, e)],
              ),
              const Divider(),
            ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, AppScope scope, _FieldEntry e) {
    final f = e.field;
    final s = e.situation;
    final texts = Theme.of(context).textTheme;
    final next = s.next;
    final waiting = scope.pending.waitingVisitsOf(f.id);
    final late = s.overdue;
    final label = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);

    return ListRow(
      title: f.identification,
      subtitle: f.currentCrop ?? 'Sem cultura',
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => FieldPage(fieldId: f.id))),
      meta: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Área: ${f.area == null ? 'não informada' : '${formatNumber(f.area)} ha'}',
            style: label,
          ),
          if (next == null)
            Text('Próxima operação: nenhuma agendada', style: label)
          else
            Text.rich(
              TextSpan(
                text: 'Próxima operação: ',
                style: label,
                children: [
                  TextSpan(
                    text: '${next.type.label}, ${s.when(next)}',
                    style: TextStyle(
                      color: s.whenColor(next),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          if (late > 0 || waiting > 0) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (late > 0)
                  StatusBadge(
                    plural(late, 'operação atrasada', 'operações atrasadas'),
                    tone: BadgeTone.danger,
                  ),
                if (waiting > 0)
                  StatusBadge(
                    '${plural(waiting, 'visita', 'visitas')} aguardando envio',
                    tone: BadgeTone.warning,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldEntry {
  _FieldEntry(this.field, this.situation);

  final Field field;
  final FieldSituation situation;
}
