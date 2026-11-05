import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import 'agenda_controller.dart';
import 'models.dart';
import 'operation_style.dart';

/// Faixa que diz se os dados estão atualizados ou vêm do aparelho.
class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key, required this.agenda});

  final AgendaController agenda;

  @override
  Widget build(BuildContext context) {
    final synced = agenda.snapshot?.syncedAt;
    final quando = synced == null ? '' : ' de ${formatDateTime(synced)}';

    final (icon, color, bg, text) = switch (agenda.sync) {
      SyncState.syncing => (Icons.sync, AppColors.textoSecundario, AppColors.apoio, 'Atualizando...'),
      SyncState.offline => (
          Icons.cloud_off_outlined,
          AppColors.alerta,
          AppColors.alertaClaro,
          agenda.hasData ? 'Sem sinal. Mostrando dados salvos$quando.' : 'Sem sinal e sem dados salvos ainda.',
        ),
      SyncState.error => (
          Icons.error_outline,
          AppColors.erro,
          AppColors.erroClaro,
          'Não foi possível atualizar. Mostrando dados salvos$quando.',
        ),
      SyncState.idle => (
          Icons.cloud_done_outlined,
          AppColors.sucesso,
          AppColors.marcaClara,
          synced == null ? 'Atualizado' : 'Atualizado em ${formatDateTime(synced)}',
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 13))),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        count == null ? title : '$title ($count)',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text, style: const TextStyle(color: AppColors.textoSecundario)),
    );
  }
}

class OperationTile extends StatelessWidget {
  const OperationTile({
    super.key,
    required this.operation,
    required this.subtitle,
    this.onTap,
    this.showDay = false,
  });

  final Operation operation;
  final String subtitle;
  final VoidCallback? onTap;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final hora = shortTime(operation.time);
    final quando = [
      if (showDay) relativeDay(operation.date),
      ?hora,
    ].join(' · ');

    return Card(
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: operation.type.color.withValues(alpha: 0.12),
          foregroundColor: operation.type.color,
          child: Icon(operation.type.icon),
        ),
        title: Text(operation.type.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (quando.isNotEmpty)
              Text(quando, style: const TextStyle(fontSize: 13, color: AppColors.textoSecundario)),
            if (!operation.pending)
              const Text('Concluída', style: TextStyle(fontSize: 12, color: AppColors.sucesso)),
          ],
        ),
      ),
    );
  }
}

class VisitTile extends StatelessWidget {
  const VisitTile({super.key, required this.visit, required this.subtitle, this.onTap});

  final Visit visit;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: const CircleAvatar(
          backgroundColor: AppColors.marcaClara,
          foregroundColor: AppColors.marcaEscura,
          child: Icon(Icons.assignment_outlined),
        ),
        title: Text(visit.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(relativeDay(visit.date),
                style: const TextStyle(fontSize: 13, color: AppColors.textoSecundario)),
            Text(
              visit.open ? 'Em aberto' : 'Finalizada',
              style: TextStyle(
                fontSize: 12,
                color: visit.open ? AppColors.alerta : AppColors.sucesso,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
