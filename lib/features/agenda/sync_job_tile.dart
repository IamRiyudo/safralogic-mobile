import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/db/app_database.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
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

/// O que a linha "Aguardando envio" escreve de um pedido: "Finalizar visita",
/// "Alterar operação", e o nome do registro embaixo.
class PendingLabel {
  const PendingLabel(this.title, this.subtitle);

  final String title;
  final String? subtitle;

  factory PendingLabel.of(PendingItem item) {
    final noun = _nouns[item.entity] ?? 'registro';
    final verb = switch (item.kind) {
      OutboxKinds.create => item.entity == 'operations' ? 'Agendar' : 'Cadastrar',
      OutboxKinds.update => 'Alterar',
      OutboxKinds.delete => 'Excluir',
      OutboxKinds.photo => 'Enviar fotos da',
      'finalize' => 'Finalizar',
      'reopen' => 'Reabrir',
      final other => other.isEmpty ? 'Alterar' : '${other[0].toUpperCase()}${other.substring(1)}',
    };
    return PendingLabel('$verb $noun', _subtitleOf(item));
  }

  static String? _subtitleOf(PendingItem item) {
    if (item.entity == 'operations') return OperationType.parse(item.data['type']).label;
    final name = item.data['title'] ?? item.data['name'] ?? item.data['identification'];
    return name is String && name.isNotEmpty ? name : null;
  }
}

/// Pedido da fila do banco na lista "Aguardando envio". Parado por recusa do
/// servidor, escreve o motivo e oferece "Tentar de novo" e "Descartar" (esta
/// com confirmação), como a visita nova.
class SyncJobTile extends StatelessWidget {
  const SyncJobTile({super.key, required this.item});

  final PendingItem item;

  static String discardTitle(PendingItem item) => item.entity == 'visits' && item.kind == 'finalize'
      ? 'Descartar a finalização?'
      : item.kind == OutboxKinds.create
      ? 'Descartar ${item.entity == 'operations' ? 'esta operação' : 'este cadastro'}?'
      : 'Descartar esta alteração?';

  static String discardMessage(PendingItem item) => item.entity == 'visits' && item.kind == 'finalize'
      ? 'A visita volta a ficar em aberto e a finalização não será enviada.'
      : item.kind == OutboxKinds.create
      ? 'Ela não será enviada e sairá do celular.'
      : 'A alteração não será enviada e o registro volta ao que era.';

  /// Pede confirmação e descarta; devolve se descartou.
  static Future<bool> confirmDiscard(BuildContext context, PendingItem item) async {
    final pending = AppScope.of(context).pending;
    final ok = await showConfirmDialog(
      context,
      title: discardTitle(item),
      message: discardMessage(item),
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (ok) await pending.discard(item);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final error = item.stopped ? item.error : null;
    final pending = AppScope.of(context).pending;
    final label = PendingLabel.of(item);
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
          meta: Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(
              item.statusLabel,
              tone: error == null ? BadgeTone.warning : BadgeTone.danger,
            ),
          ),
        ),
        if (error != null)
          SyncJobActions(
            message: error,
            onRetry: () => pending.retry(item),
            onDiscard: () => confirmDiscard(context, item),
          ),
      ],
    );
  }
}

/// Motivo da recusa com as duas saídas, para a lista e para a tela da visita.
class SyncJobActions extends StatelessWidget {
  const SyncJobActions({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onDiscard,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
  });

  final EdgeInsetsGeometry padding;

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppAlert(message: message),
          const SizedBox(height: 12),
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
      ),
    );
  }
}
