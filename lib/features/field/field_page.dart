import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/db/app_database.dart' show OutboxKinds;
import '../../core/format.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../agenda/agenda_controller.dart';
import '../agenda/models.dart';
import '../agenda/operation_detail_page.dart';
import '../agenda/operation_style.dart';
import '../calculator/calculator_page.dart';
import '../cycles/cycles_repository.dart';
import '../cycles/cycles_tab.dart';
import '../farms/farm_page.dart';
import '../zarc/planting_window_card.dart';
import '../zarc/planting_window_repository.dart';
import '../soil/soil_tab.dart';
import '../visit/visit_detail_page.dart';
import '../visit/visit_form_page.dart';
import 'field_form_page.dart';
import 'field_situation.dart';
import 'vigor/vigor_repository.dart';
import 'vigor/vigor_tab.dart';

/// Ficha do talhão: resumo, operações e visitas, a partir do que está
/// guardado no aparelho (abre sem sinal).
class FieldPage extends StatefulWidget {
  const FieldPage({super.key, required this.fieldId, this.portalTab});

  final int fieldId;

  /// A aba pelo nome do portal (`?aba=operacoes` do link do assistente).
  final String? portalTab;

  @override
  State<FieldPage> createState() => _FieldPageState();
}

enum _Tab { visits, operations, cycles, soil, vigor }

class _FieldPageState extends State<FieldPage> {
  late _Tab _tab = switch (widget.portalTab) {
    'operacoes' => _Tab.operations,
    'safras' => _Tab.cycles,
    'laudos' || 'solo' => _Tab.soil,
    'vigor' => _Tab.vigor,
    _ => _Tab.visits,
  };

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final agenda = scope.agenda;

    return ListenableBuilder(
      listenable: Listenable.merge([agenda, scope.pending]),
      builder: (context, _) {
        final field = agenda.field(widget.fieldId);
        final farm = field == null ? null : agenda.farm(field.farmId);

        return Scaffold(
          appBar: AppBar(
            title: Text(farm?.name ?? 'Talhões'),
            actions: field == null ? null : [FieldActionButtons(field: field)],
          ),
          body: RefreshIndicator(
            onRefresh: agenda.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: field == null
                  ? _missing(context, agenda)
                  : _content(context, scope, field, farm),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _missing(BuildContext context, AgendaController agenda) {
    if (agenda.snapshot == null && agenda.sync == SyncState.syncing) {
      return const [
        Surface(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              Skeleton(height: 32),
              SizedBox(height: 16),
              Skeleton(height: 96),
              SizedBox(height: 16),
              Skeleton(height: 64),
            ],
          ),
        ),
      ];
    }
    return [
      Surface(
        child: EmptyState(
          icon: LucideIcons.searchX,
          title: 'Talhão não encontrado',
          message: 'Ele pode ter sido excluído, ou ainda não foi baixado para o celular.',
          action: OutlinedButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Voltar para talhões'),
          ),
        ),
      ),
    ];
  }

  List<Widget> _content(
    BuildContext context,
    AppScope scope,
    Field field,
    Farm? farm,
  ) {
    final agenda = scope.agenda;
    final operations = agenda.operationsOf(field.id);
    // O envio é automático: a visita que só espera aparece normal na lista. A que
    // parou (recusa ou conflito) precisa da pessoa e fica em "Envio parado".
    final pending = [
      for (final i in scope.pending.items)
        if (i.isVisitUpload && i.data['fieldId'] == field.id && i.stopped) i,
    ];
    final hidden = {for (final i in pending) if (i.kind == OutboxKinds.create) ...i.ids};
    final visits = agenda.visitsOf(field.id).where((v) => !hidden.contains(v.id)).toList();
    final situation = FieldSituation(operations);
    final crop = field.currentCrop ?? 'Sem cultura';

    return [
      PageHeader(title: field.identification),
      if (agenda.sync == SyncState.offline ||
          agenda.sync == SyncState.error) ...[
        const SizedBox(height: 16),
        AppAlert(
          kind: AlertKind.warning,
          icon: agenda.sync == SyncState.offline ? LucideIcons.cloudOff : null,
          message: agenda.sync == SyncState.offline
              ? 'Sem sinal. Mostrando dados salvos${_since(agenda)}.'
              : 'Não foi possível atualizar. Mostrando dados salvos${_since(agenda)}.',
          actionLabel: 'Tentar de novo',
          onAction: agenda.refresh,
        ),
      ],
      const SizedBox(height: 24),
      _Summary(field: field, situation: situation, crop: crop, farmName: farm?.name),
      const SizedBox(height: 24),
      PlantingWindowCard(
        fieldId: field.id,
        repository: PlantingWindowRepository(scope.api.dio),
        plantingDate: _nextPlanting(operations),
        onDefineCrop: () => openFieldForm(context, field: field),
        onCheckFarm: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => FarmPage(farmId: field.farmId)),
        ),
      ),
      const SizedBox(height: 24),
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TabBar(
              tab: _tab,
              visits: visits.length + pending.length,
              operations: operations.length,
              onChanged: (t) => setState(() => _tab = t),
            ),
            switch (_tab) {
              _Tab.visits => _VisitsTab(field: field, visits: visits, pending: pending),
              _Tab.operations => _OperationsTab(operations: operations, situation: situation),
              _Tab.cycles => CyclesTab(
                fieldId: field.id,
                culture: field.currentCrop,
                fieldArea: field.area,
              ),
              _Tab.soil => SoilTab(
                fieldId: field.id,
                onOpenCalculator: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => CalculatorPage(fieldId: field.id)),
                ),
              ),
              _Tab.vigor => VigorTab(
                field: field,
                farm: farm,
                repository: VigorRepository(scope.api.dio),
                loadCycles: () => CyclesRepository(scope.local).ofField(field.id),
              ),
            },
          ],
        ),
      ),
    ];
  }

  /// A data do próximo plantio agendado e ainda não feito, se houver.
  DateTime? _nextPlanting(List<Operation> operations) {
    final today = dateOnly(DateTime.now());
    final dates = [
      for (final o in operations)
        if (o.type == OperationType.planting && o.pending && !dateOnly(o.date).isBefore(today)) dateOnly(o.date),
    ]..sort();
    return dates.firstOrNull;
  }

  String _since(AgendaController agenda) {
    final synced = agenda.snapshot?.syncedAt;
    return synced == null ? '' : ' de ${formatDateTime(synced)}';
  }
}

/// Resumo do talhão (`ResumoTalhao` do web): próxima operação, área e quantas
/// operações já foram feitas. No celular a próxima operação vem primeiro (é a
/// que pede ação) e área e progresso dividem a linha de baixo.
class _Summary extends StatelessWidget {
  const _Summary({required this.field, required this.situation, required this.crop, this.farmName});

  final Field field;

  /// Cultura e fazenda moram dentro da caixa, em rótulo e valor, e não sob o título.
  final String crop;
  final String? farmName;
  final FieldSituation situation;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final next = situation.next;

    final nextCell = Padding(
      padding: const EdgeInsets.all(20),
      child: next == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Próxima operação', style: grey),
                const SizedBox(height: 4),
                Text(
                  'Nenhuma agendada',
                  style: texts.bodyLarge?.copyWith(
                    color: AppColors.textoSecundario,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Metric(label: 'Próxima operação', value: next.type.label),
                const SizedBox(height: 4),
                Text(
                  situation.when(next),
                  style: texts.bodySmall?.copyWith(
                    color: situation.whenColor(next),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
    );

    final big = texts.displaySmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final unit = texts.titleLarge?.copyWith(
      color: AppColors.textoSecundario,
      fontWeight: FontWeight.w400,
    );

    final areaCell = Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Área', style: grey),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: field.area == null
                    ? 'Não informada'
                    : formatNumber(field.area),
                style: field.area == null
                    ? texts.bodyLarge?.copyWith(
                        color: AppColors.textoSecundario,
                      )
                    : big,
                children: [
                  if (field.area != null) TextSpan(text: ' ha', style: unit),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text('Solo: ${field.soilType ?? 'não informado'}', style: grey),
        ],
      ),
    );

    final total = situation.total;
    final doneCell = Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Operações feitas', style: grey),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: '${situation.done}',
                style: big,
                children: [TextSpan(text: ' de $total', style: unit)],
              ),
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 12),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: situation.done / total,
                  minHeight: 8,
                  backgroundColor: AppColors.divisoria,
                  color: AppColors.sucesso,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              situation.summary,
              style: texts.bodySmall?.copyWith(
                color: situation.overdue > 0
                    ? AppColors.erroForte
                    : AppColors.textoSecundario,
                fontWeight: situation.overdue > 0
                    ? FontWeight.w500
                    : FontWeight.w400,
              ),
            ),
          ],
        ],
      ),
    );

    final identityCell = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailLine(label: 'Cultura', value: crop),
          DetailLine(label: 'Fazenda', value: farmName),
        ],
      ),
    );

    return Semantics(
      container: true,
      label: 'Resumo do talhão',
      child: Surface(
        child: LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < 360) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  nextCell,
                  const Divider(),
                  areaCell,
                  const Divider(),
                  doneCell,
                  const Divider(),
                  identityCell,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                nextCell,
                const Divider(),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: areaCell),
                      const VerticalDivider(),
                      Expanded(child: doneCell),
                    ],
                  ),
                ),
                const Divider(),
                identityCell,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Abas da ficha (`Tabs` do web): faixa `muted/60`, aba ativa em cartão com
/// filete verde embaixo, contagem em cinza quando já se sabe. Alvo de 48 px.
/// Com cinco abas, abaixo de 100 px por aba a faixa rola na horizontal.
class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.tab,
    required this.visits,
    required this.operations,
    required this.onChanged,
  });

  final _Tab tab;
  final int visits;
  final int operations;
  final ValueChanged<_Tab> onChanged;

  static const _minTabWidth = 112.0;

  @override
  Widget build(BuildContext context) {
    final tabs = <(_Tab, String, int?)>[
      (_Tab.visits, 'Visitas', visits),
      (_Tab.operations, 'Operações', operations),
      (_Tab.cycles, 'Safras', null),
      (_Tab.soil, 'Laudos', null),
      (_Tab.vigor, 'Vigor', null),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.apoio60,
        border: Border(bottom: BorderSide(color: AppColors.divisoria)),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final fits = c.maxWidth >= _minTabWidth * tabs.length;
          final buttons = [
            for (final t in tabs)
              fits
                  ? Expanded(child: _tabButton(context, t.$1, t.$2, t.$3))
                  : SizedBox(width: _minTabWidth, child: _tabButton(context, t.$1, t.$2, t.$3)),
          ];
          return fits
              ? Row(children: buttons)
              : SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: buttons));
        },
      ),
    );
  }

  Widget _tabButton(BuildContext context, _Tab value, String label, int? count) {
    final selected = tab == value;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: selected ? null : () => onChanged(value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.cartao : null,
            border: Border(
              bottom: BorderSide(
                color: selected ? AppColors.marca : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text.rich(
            TextSpan(
              text: label,
              children: [
                if (count != null)
                  TextSpan(
                    text: '  $count',
                    style: const TextStyle(
                      color: AppColors.textoSecundario,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: selected ? AppColors.texto : AppColors.textoSecundario,
            ),
          ),
        ),
      ),
    );
  }
}

const _pageSize = 20;

/// Lista que cresce nasce paginada: 20 por vez, com o total escrito.
class _Paged extends StatefulWidget {
  const _Paged({required this.count, required this.itemBuilder});

  final int count;
  final Widget Function(int index) itemBuilder;

  @override
  State<_Paged> createState() => _PagedState();
}

class _PagedState extends State<_Paged> {
  int _shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final shown = widget.count < _shown ? widget.count : _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowList(
          children: [for (var i = 0; i < shown; i++) widget.itemBuilder(i)],
        ),
        if (widget.count > _pageSize) ...[
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  'Mostrando 1 a $shown de ${widget.count}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.textoSecundario),
                ),
                if (shown < widget.count) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setState(() => _shown += _pageSize),
                    child: const Text('Mostrar mais'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _VisitsTab extends StatelessWidget {
  const _VisitsTab({
    required this.field,
    required this.visits,
    required this.pending,
  });

  final Field field;
  final List<Visit> visits;
  final List<PendingItem> pending;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => VisitFormPage(
                  fieldId: field.id,
                  fieldName: field.identification,
                ),
              ),
            ),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Registrar visita'),
          ),
        ),
        if (pending.isNotEmpty) ...[
          const Divider(),
          const GroupHeader('Envio parado'),
          const Divider(),
          RowList(children: [for (final p in pending) _PendingRow(visit: p)]),
        ],
        if (visits.isNotEmpty || pending.isEmpty) const Divider(),
        if (visits.isNotEmpty)
          _Paged(
            count: visits.length,
            itemBuilder: (i) => _VisitRow(visit: visits[i]),
          )
        else if (pending.isEmpty)
          const EmptyState(
            icon: LucideIcons.clipboardList,
            title: 'Nenhuma visita neste talhão',
            message: 'As visitas registradas aqui e no sistema aparecem nesta lista, da mais recente para a mais antiga.',
          ),
      ],
    );
  }
}

class _VisitRow extends StatelessWidget {
  const _VisitRow({required this.visit});

  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final items = visit.diagnosticItems;
    final shown = items.take(3).toList();
    final diagnosis = visit.diagnostico;

    return ListRow(
      title: visit.title,
      subtitle: formatDate(visit.date),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VisitDetailPage(visit: visit, showFieldButton: false),
        ),
      ),
      meta: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StatusBadge(
                visit.open ? 'Em aberto' : 'Finalizada',
                tone: visit.open ? BadgeTone.warning : BadgeTone.success,
              ),
              if (visit.photoCount > 0)
                StatusBadge(
                  plural(visit.photoCount, 'foto', 'fotos'),
                  icon: LucideIcons.camera,
                ),
            ],
          ),
          if (diagnosis != null && diagnosis.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Diagnóstico: $diagnosis',
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (shown.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final d in shown)
                  StatusBadge(
                    '${d.name}, ${severityLabel(d.nivel).toLowerCase()}',
                    tone: switch (d.nivel) {
                      'SEVERO' => BadgeTone.danger,
                      'MODERADO' => BadgeTone.warning,
                      _ => BadgeTone.neutral,
                    },
                  ),
                if (items.length > shown.length)
                  StatusBadge('mais ${items.length - shown.length}'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Visita que ainda está no aparelho. Com erro, mostra o motivo escrito e as
/// duas saídas (tentar de novo ou descartar, esta com confirmação).
class _PendingRow extends StatelessWidget {
  const _PendingRow({required this.visit});

  final PendingItem visit;

  @override
  Widget build(BuildContext context) {
    final pending = AppScope.of(context).pending;
    final error = visit.stopped ? visit.error : null;
    final date = DateTime.tryParse('${visit.data['date']}');

    return ListRow(
      title: (visit.data['title'] as String?) ?? 'Visita',
      subtitle:
          '${date == null ? '' : '${formatDate(date)}, '}${plural(visit.photoCount, 'foto', 'fotos')}',
      meta: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(
              visit.statusLabel,
              tone: error == null ? BadgeTone.warning : BadgeTone.danger,
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            AppAlert(message: error),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => pending.retry(visit),
              icon: const Icon(LucideIcons.refreshCw, size: 16),
              label: const Text('Tentar enviar de novo'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Descartar esta visita',
                  message: visit.kind == OutboxKinds.create
                      ? 'Ela e as fotos serão apagadas do celular. Não dá para desfazer.'
                      : 'As fotos que ainda não subiram serão apagadas do celular. Não dá para desfazer.',
                  confirmLabel: 'Descartar visita',
                  destructive: true,
                );
                if (ok) await pending.discard(visit);
              },
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: const Text('Descartar visita'),
            ),
          ],
        ],
      ),
    );
  }
}

class _OperationsTab extends StatelessWidget {
  const _OperationsTab({required this.operations, required this.situation});

  final List<Operation> operations;
  final FieldSituation situation;

  @override
  Widget build(BuildContext context) {
    if (operations.isEmpty) {
      return const EmptyState(
        icon: LucideIcons.sprout,
        title: 'Nenhuma operação nesta safra',
        message:
            'Aqui aparecem as operações da safra em andamento. Sem safra ativa a lista fica vazia, mesmo que o talhão tenha operações antigas.',
      );
    }
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);

    return _Paged(
      count: operations.length,
      itemBuilder: (i) {
        final o = operations[i];
        final hour = shortTime(o.time);
        final overdue = situation.isOverdue(o);
        return ListRow(
          title: o.type.label,
          subtitle: hour == null
              ? formatDate(o.date)
              : '${formatDate(o.date)} às $hour',
          leading: ExcludeSemantics(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: o.type.color,
                shape: BoxShape.circle,
              ),
            ),
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  OperationDetailPage(operation: o, showFieldButton: false),
            ),
          ),
          meta: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (o.area != null)
                Text('Área: ${formatNumber(o.area)} ha', style: grey),
              const SizedBox(height: 4),
              StatusBadge(
                o.pending ? (overdue ? 'Atrasada' : 'Pendente') : 'Finalizada',
                tone: o.pending
                    ? (overdue ? BadgeTone.danger : BadgeTone.warning)
                    : BadgeTone.success,
              ),
            ],
          ),
        );
      },
    );
  }
}
