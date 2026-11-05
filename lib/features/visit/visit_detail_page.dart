import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/db/app_database.dart' show OutboxKinds;
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../agenda/agenda_widgets.dart' show pluralize;
import '../agenda/detail_widgets.dart';
import '../agenda/models.dart';
import '../agenda/sync_job_tile.dart';
import '../common/error_text.dart';
import '../field/field_page.dart';
import 'remote_photo.dart';
import 'visit_form_page.dart';
import 'visit_repository.dart';

/// Visita (`VisitaFormDialog` do web): as partes respondem "qual visita", "o
/// que foi visto", "próximas etapas" e "fotos", cada uma numa [Surface] com
/// título; nada solto no fundo. Visita em aberto pode ser editada e finalizada;
/// qualquer uma pode ser excluída. Tudo grava no aparelho na hora e sobe quando
/// houver sinal (o servidor confere as regras no envio): a tela mostra
/// "Finalização aguardando envio" até subir, e a recusa fica escrita com as saídas.
class VisitDetailPage extends StatefulWidget {
  const VisitDetailPage({
    super.key,
    required this.visit,
    this.showFieldButton = true,
    this.repository,
  });

  final Visit visit;
  final bool showFieldButton;

  /// Troca nos testes; por padrão grava no banco do aparelho.
  final VisitRepository? repository;

  @override
  State<VisitDetailPage> createState() => _VisitDetailPageState();
}

class _VisitDetailPageState extends State<VisitDetailPage> {
  bool _busy = false;
  String? _error;

  VisitRepository get _repository => widget.repository ?? VisitRepository.fromScope(AppScope.of(context));

  Future<void> _edit() async {
    final field = AppScope.of(context).agenda.field(widget.visit.fieldId);
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VisitFormPage(
          fieldId: widget.visit.fieldId,
          fieldName: field?.identification ?? '',
          existing: widget.visit,
          repository: widget.repository,
        ),
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _finalize() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Finalizar visita',
      message: 'Encerrar "${widget.visit.title}"? A hora de término será registrada e a visita não poderá mais ser editada.',
      confirmLabel: 'Finalizar visita',
    );
    if (!ok || !mounted) return;
    await _run(
      () => _repository.finalize(widget.visit.id),
      'Não foi possível finalizar a visita.',
      done: 'Visita finalizada',
    );
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Excluir visita',
      message: 'Excluir "${widget.visit.title}" apaga também as fotos dela. Não dá para desfazer.',
      confirmLabel: 'Excluir visita',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(
      () => _repository.delete(widget.visit.id),
      'Não foi possível excluir a visita.',
      done: 'Visita excluída',
    );
  }

  Future<void> _run(
    Future<Object?> Function() action,
    String fallback, {
    required String done,
  }) async {
    final scope = AppScope.of(context);
    final navigator = Navigator.of(context);
    final toast = AppToast.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (scope.coordinator?.activity == SyncActivity.offline) {
        toast.show('Salvo no aparelho, será enviado quando houver sinal.', kind: ToastKind.warning);
      } else {
        toast.show(done, description: widget.visit.title);
      }
      if (mounted) navigator.pop();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e, fallback);
      });
    }
  }

  Visit get visit => widget.visit;
  bool get showFieldButton => widget.showFieldButton;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.agenda, scope.pending]),
      builder: (context, _) {
        // Depois que a finalização sobe, a agenda atualizada diz que fechou.
        final fresh = scope.agenda.snapshot?.visits
            .where((x) => x.id == visit.id)
            .firstOrNull;
        final open = visit.open && fresh?.open != false;
        final waiting = scope.pending.of('visits', visit.id);
        final queued = waiting.where((i) => i.kind == 'finalize').firstOrNull;
        final photos = waiting.where((i) => i.kind == OutboxKinds.photo || i.kind == OutboxKinds.create).fold(0, (n, i) => n + i.photoCount);
        return _page(context, open: open, queued: queued, waitingPhotos: photos);
      },
    );
  }

  Widget _page(BuildContext context, {required bool open, PendingItem? queued, int waitingPhotos = 0}) {
    final scope = AppScope.of(context);
    final agenda = scope.agenda;
    final field = agenda.field(visit.fieldId);
    final farm = field == null ? null : agenda.farm(field.farmId);
    final v = visit;
    final texts = Theme.of(context).textTheme;

    final seen = hasText(v.diagnostico) || hasText(v.atividades);

    return Scaffold(
      appBar: AppBar(title: const Text('Visita técnica')),
      bottomNavigationBar: _Actions(
        open: open && queued == null,
        busy: _busy,
        error: _error,
        onEdit: _edit,
        onFinalize: _finalize,
        onDelete: _delete,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Surface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    v.title,
                    style: texts.titleLarge,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 8),
                queued != null
                    ? const StatusBadge(
                        'Finalização aguardando envio',
                        tone: BadgeTone.warning,
                        icon: LucideIcons.cloudUpload,
                      )
                    : open
                    ? const StatusBadge(
                        'Em aberto',
                        tone: BadgeTone.warning,
                        icon: LucideIcons.clock,
                      )
                    : const StatusBadge(
                        'Finalizada',
                        tone: BadgeTone.success,
                        icon: LucideIcons.circleCheck,
                      ),
                if (queued != null && queued.stopped && queued.error != null)
                  SyncJobActions(
                    message: queued.error!,
                    padding: const EdgeInsets.only(top: 12),
                    onRetry: () => scope.pending.retry(queued),
                    onDiscard: () => SyncJobTile.confirmDiscard(context, queued),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Qual visita',
            padded: false,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                child: Column(
                  children: [
                    DetailLine(label: 'Data', value: formatDate(v.date)),
                    ...detailLines([
                      ('Fazenda', farm?.name),
                      ('Talhão', field?.identification),
                    ]),
                    if (field == null)
                      const DetailLine(
                        label: 'Talhão',
                        value: 'Não encontrado neste aparelho',
                      ),
                  ],
                ),
              ),
              if (showFieldButton && field != null) ...[
                const Divider(),
                ListRow(
                  title: 'Abrir ficha do talhão',
                  leading: const Icon(
                    LucideIcons.landPlot,
                    size: 16,
                    color: AppColors.textoSecundario,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FieldPage(fieldId: field.id),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (seen) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: 'O que foi visto',
              children: [
                DetailText('Diagnóstico geral', v.diagnostico),
                DetailText('Atividades realizadas', v.atividades),
              ],
            ),
          ],
          if (v.diagnosticItems.isNotEmpty) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: 'Itens diagnósticos',
              trailing: DetailCount(v.diagnosticItems.length),
              padded: false,
              children: [
                RowList(
                  children: [
                    for (final d in v.diagnosticItems)
                      ListRow(
                        title: d.name,
                        subtitle: libraryTypeLabel(d.type).isEmpty
                            ? null
                            : libraryTypeLabel(d.type),
                        trailing: _Severity(d.nivel),
                      ),
                  ],
                ),
              ],
            ),
          ],
          if (hasText(v.proximasEtapas)) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: 'Próximas etapas',
              children: [DetailText('O que fica combinado', v.proximasEtapas)],
            ),
          ],
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Fotos',
            trailing: DetailCount(v.photoCount),
            padded: v.photoKeys.isNotEmpty || waitingPhotos > 0,
            children: [
              if (waitingPhotos > 0)
                Padding(
                  padding: EdgeInsets.only(bottom: v.photoKeys.isEmpty ? 0 : 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: StatusBadge(
                      '$waitingPhotos ${pluralize(waitingPhotos, 'foto aguardando envio', 'fotos aguardando envio')}',
                      tone: BadgeTone.warning,
                      icon: LucideIcons.cloudUpload,
                    ),
                  ),
                ),
              if (v.photoKeys.isEmpty && waitingPhotos == 0)
                const EmptyState(
                  icon: LucideIcons.imageOff,
                  title: 'Nenhuma foto nesta visita',
                )
              else if (v.photoKeys.isNotEmpty)
                GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < v.photoKeys.length; i++)
                      RemotePhoto(
                        objectKey: v.photoKeys[i],
                        index: i + 1,
                        total: v.photoKeys.length,
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Severidade do item (`Badge` do web): leve é verde, moderado âmbar e severo
/// vermelho, sempre com o nível escrito.
class _Severity extends StatelessWidget {
  const _Severity(this.nivel);

  final String nivel;

  @override
  Widget build(BuildContext context) {
    final tone = switch (nivel) {
      'SEVERO' => BadgeTone.danger,
      'MODERADO' => BadgeTone.warning,
      _ => BadgeTone.success,
    };
    return StatusBadge(severityLabel(nivel), tone: tone);
  }
}

/// Barra fixa de ações, abaixo da lista (sobe com o teclado e não cobre
/// conteúdo). Em aberto: Editar e Finalizar; sempre: Excluir. O erro fica
/// aqui, escrito, e não em aviso passageiro.
class _Actions extends StatelessWidget {
  const _Actions({
    required this.open,
    required this.busy,
    required this.error,
    required this.onEdit,
    required this.onFinalize,
    required this.onDelete,
  });

  final bool open;
  final bool busy;
  final String? error;
  final VoidCallback onEdit;
  final VoidCallback onFinalize;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cartao,
      shape: const Border(top: BorderSide(color: AppColors.divisoria)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error != null) ...[
                AppAlert(message: error!),
                const SizedBox(height: 12),
              ],
              if (open) ...[
                FilledButton.icon(
                  onPressed: busy ? null : onFinalize,
                  icon: const Icon(LucideIcons.circleCheck, size: 18),
                  label: Text(busy ? 'Aguarde…' : 'Finalizar visita'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : onEdit,
                  icon: const Icon(LucideIcons.pencil, size: 16),
                  label: const Text('Editar visita'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: busy ? null : onDelete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.erroForte,
                  side: const BorderSide(color: AppColors.erro),
                ),
                icon: const Icon(LucideIcons.trash2, size: 16),
                label: const Text('Excluir visita'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
