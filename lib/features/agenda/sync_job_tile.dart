import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/sync/sync_job.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';

/// Pedido da `SyncQueue` na lista "Aguardando envio". Parado por recusa do
/// servidor, escreve o motivo e oferece "Tentar de novo" e "Descartar" (esta
/// com confirmação), como a visita da fila de visitas.
class SyncJobTile extends StatelessWidget {
  const SyncJobTile({super.key, required this.job});

  final SyncJob job;

  static String discardTitle(SyncJob job) =>
      job.kind == SyncKinds.finalizeVisit
      ? 'Descartar a finalização?'
      : 'Descartar esta operação?';

  static String discardMessage(SyncJob job) =>
      job.kind == SyncKinds.finalizeVisit
      ? 'A visita continua em aberto e a finalização não será enviada.'
      : 'Ela não será enviada e sairá do celular.';

  /// Pede confirmação e descarta; devolve se descartou.
  static Future<bool> confirmDiscard(BuildContext context, SyncJob job) async {
    final queue = AppScope.of(context).syncQueue;
    final ok = await showConfirmDialog(
      context,
      title: discardTitle(job),
      message: discardMessage(job),
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (ok) await queue.discard(job.localId);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final error = job.blocked ? job.lastError : null;
    final queue = AppScope.of(context).syncQueue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListRow(
          title: job.title,
          subtitle: job.subtitle,
          leading: Icon(
            error == null ? LucideIcons.cloudUpload : LucideIcons.triangleAlert,
            size: 16,
            color: AppColors.textoSecundario,
          ),
          meta: Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(
              job.statusLabel,
              tone: error == null ? BadgeTone.warning : BadgeTone.danger,
            ),
          ),
        ),
        if (error != null)
          SyncJobActions(
            message: error,
            onRetry: () => queue.retry(job.localId),
            onDiscard: () => confirmDiscard(context, job),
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
