import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/db/app_database.dart';
import '../../core/format.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../producers/producer_form_page.dart';
import '../sync/conflict_page.dart';
import '../producers/producer_models.dart';
import '../producers/producers_repository.dart';
import 'agenda_widgets.dart' show pluralize;
import 'models.dart';

const _nouns = {
  'visits': 'visita',
  'operations': 'operação',
  'fields': 'talhão',
  'farms': 'fazenda',
  'producers': 'produtor',
  'cycles': 'safra',
  'library': 'item da biblioteca',
  'soil-analyses': 'análise de solo',
  'soil-analysis-layers': 'camada da análise',
  'soil-calculations': 'cálculo',
  'reports': 'relatório',
};

const _pluralNouns = {
  'visits': 'visitas',
  'operations': 'operações',
  'fields': 'talhões',
  'farms': 'fazendas',
  'producers': 'produtores',
  'cycles': 'safras',
  'library': 'itens da biblioteca',
  'soil-analyses': 'análises de solo',
  'soil-analysis-layers': 'camadas da análise',
  'soil-calculations': 'cálculos',
  'reports': 'relatórios',
};

/// "2 fazendas, 1 talhão e 1 visita": o que se perde junto ao descartar.
String dependentsText(List<PendingItem> dependents) {
  final counts = <String, int>{};
  for (final item in dependents) {
    counts[item.entity] = (counts[item.entity] ?? 0) + 1;
  }
  final parts = [
    for (final MapEntry(key: entity, value: count) in counts.entries)
      '$count ${pluralize(count, _nouns[entity] ?? 'registro', _pluralNouns[entity] ?? 'registros')}',
  ];
  if (parts.length < 2) return parts.join();
  return '${parts.take(parts.length - 1).join(', ')} e ${parts.last}';
}

/// O que a linha "Aguardando envio" escreve de um pedido: "Finalizar visita",
/// "Alterar operação", e o nome do registro embaixo.
class PendingLabel {
  const PendingLabel(this.title, this.subtitle);

  final String title;
  final String? subtitle;

  factory PendingLabel.of(PendingItem item) {
    final noun = _nouns[item.entity] ?? 'registro';
    final verb = switch (item.kind) {
      OutboxKinds.create => switch (item.entity) {
        'operations' => 'Agendar',
        'soil-calculations' => 'Salvar',
        _ => 'Cadastrar',
      },
      OutboxKinds.update => 'Alterar',
      OutboxKinds.delete => 'Excluir',
      OutboxKinds.photo => 'Enviar fotos da',
      'finalize' => 'Finalizar',
      'reopen' => 'Reabrir',
      'harvest' => 'Lançar colheita da',
      'expectedPrice' => 'Informar preço esperado da',
      'cost' => 'Informar custo da',
      final other => other.isEmpty ? 'Alterar' : '${other[0].toUpperCase()}${other.substring(1)}',
    };
    return PendingLabel('$verb $noun', _subtitleOf(item));
  }

  static String? _subtitleOf(PendingItem item) {
    if (item.entity == 'operations') return OperationType.parse(item.data['type']).label;
    final name = item.data['title'] ?? item.data['name'] ?? item.data['identification'] ?? item.data['methodName'];
    return name is String && name.isNotEmpty ? name : null;
  }
}

/// Pedido da fila do banco na lista "Aguardando envio". Parado por recusa do
/// servidor, escreve o motivo e oferece "Tentar de novo" e "Descartar" (esta
/// com confirmação), como a visita nova.
class SyncJobTile extends StatelessWidget {
  const SyncJobTile({super.key, required this.item, this.showRecordedAt = false});

  final PendingItem item;

  /// A tela "Aguardando envio" mostra quando a pessoa fez o registro.
  final bool showRecordedAt;

  /// "05/11/2026 às 14:32"
  static String recordedAtText(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${formatDate(d)} às ${two(d.hour)}:${two(d.minute)}';
  }

  static String discardTitle(PendingItem item) => item.entity == 'visits' && item.kind == 'finalize'
      ? 'Descartar a finalização?'
      : item.kind == OutboxKinds.create
      ? 'Descartar ${item.entity == 'operations' ? 'esta operação' : 'este cadastro'}?'
      : 'Descartar esta alteração?';

  static String discardMessage(
    PendingItem item, {
    List<PendingItem> dependents = const [],
  }) {
    if (item.entity == 'visits' && item.kind == 'finalize') {
      return 'A visita volta a ficar em aberto e a finalização não será enviada.';
    }
    if (item.kind != OutboxKinds.create) {
      return 'A alteração não será enviada e o registro volta ao que era.';
    }
    final subject = item.entity == 'operations'
        ? 'Esta operação não será enviada e sairá'
        : 'Este cadastro não será enviado e sairá';
    return dependents.isEmpty
        ? '$subject do celular.'
        : '$subject do celular, junto com o que depende dele: ${dependentsText(dependents)}.';
  }

  /// Pede confirmação e descarta; devolve se descartou.
  static Future<bool> confirmDiscard(BuildContext context, PendingItem item) async {
    final pending = AppScope.of(context).pending;
    final ok = await showConfirmDialog(
      context,
      title: discardTitle(item),
      message: discardMessage(item, dependents: pending.dependentsOf(item)),
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (ok) await pending.discard(item);
    return ok;
  }

  /// O documento é o único dado do produtor que as telas de edição não mostram.
  bool get _fixable => item.entity == 'producers' && item.kind == OutboxKinds.create;

  Future<void> _fix(BuildContext context) async {
    final repository = ProducersRepository(AppScope.of(context).local);
    final id = item.ids.first;
    final producer = await repository.find(id);
    final document = await repository.unsentDocument(id);
    if (!context.mounted) return;
    await Navigator.of(context).push<Producer>(
      MaterialPageRoute(
        builder: (_) => ProducerFormPage(
          producer: producer,
          repository: repository,
          unsentDocument: document,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = item.stopped ? item.error : null;
    final pending = AppScope.of(context).pending;
    final label = PendingLabel.of(item);
    final waiting = pending.dependentsOf(item).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListRow(
          title: label.title,
          subtitle: label.subtitle,
          leading: Icon(
            error == null ? LucideIcons.cloudUpload : LucideIcons.triangleAlert,
            size: 16,
            color: AppColors.textoSecundario,
          ),
          meta: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusBadge(
                item.isConflict ? 'Conflito' : item.statusLabel,
                tone: error == null ? BadgeTone.warning : BadgeTone.danger,
              ),
              if (showRecordedAt && item.createdAt != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Registrado em ${recordedAtText(item.createdAt!)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                ),
              ],
              if (showRecordedAt && item.photoCount > 0)
                Text(
                  '${item.photoCount} ${pluralize(item.photoCount, 'foto', 'fotos')}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                ),
            ],
          ),
        ),
        if (error != null)
          SyncJobActions(
            onResolve: item.conflict == null
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => ConflictPage(item: item)),
                  ),
            message: waiting == 0
                ? error
                : '$error ${pluralize(waiting, '1 envio depende', '$waiting envios dependem')} deste.',
            onFix: _fixable ? () => _fix(context) : null,
            onRetry: () => pending.retry(item),
            onDiscard: () => confirmDiscard(context, item),
          ),
      ],
    );
  }
}

/// Motivo da recusa com as saídas, para a lista e para a tela da visita. [onFix]
/// abre o que precisa ser corrigido, quando a recusa depende de um dado.
class SyncJobActions extends StatelessWidget {
  const SyncJobActions({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onDiscard,
    this.onFix,
    this.onResolve,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
  });

  final EdgeInsetsGeometry padding;

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;
  final VoidCallback? onFix;

  /// Conflito: abre as duas versões. No lugar de "Tentar de novo", que voltaria a
  /// bater no mesmo conflito.
  final VoidCallback? onResolve;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppAlert(message: message),
          const SizedBox(height: 12),
          if (onResolve != null)
            FilledButton.icon(
              onPressed: onResolve,
              icon: const Icon(LucideIcons.gitCompare, size: 16),
              label: const Text('Resolver conflito'),
            )
          else ...[
          if (onFix != null) ...[
            FilledButton.icon(
              onPressed: onFix,
              icon: const Icon(LucideIcons.pencil, size: 16),
              label: const Text('Corrigir'),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(LucideIcons.rotateCw, size: 16),
                  label: const Text('Tentar de novo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onDiscard,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.erroForte,
                    side: const BorderSide(color: AppColors.erro),
                  ),
                  icon: const Icon(LucideIcons.trash2, size: 16),
                  label: const Text('Descartar'),
                ),
              ),
            ],
          ),
          ],
        ],
      ),
    );
  }
}
