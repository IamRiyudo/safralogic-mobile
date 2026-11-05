import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../agenda/sync_job_tile.dart';

/// As três partes da lista, na ordem em que aparecem.
class PendingGroups {
  PendingGroups(List<PendingItem> items)
    : stopped = [for (final i in items) if (i.stopped && !i.isConflict) i],
      conflicts = [for (final i in items) if (i.isConflict) i],
      queued = [for (final i in items) if (!i.stopped) i];

  final List<PendingItem> stopped;
  final List<PendingItem> conflicts;
  final List<PendingItem> queued;

  bool get isEmpty => stopped.isEmpty && conflicts.isEmpty && queued.isEmpty;
}

/// "Aguardando envio": tudo o que ainda não subiu, em partes com título, o último
/// envio que deu certo e o botão "Enviar agora". A lista é preguiçosa: fila grande
/// só monta as linhas que aparecem.
class PendingSendsPage extends StatelessWidget {
  const PendingSendsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final coordinator = scope.coordinator;
    return Scaffold(
      appBar: AppBar(title: const Text('Aguardando envio')),
      body: ListenableBuilder(
        listenable: Listenable.merge([scope.pending, ?coordinator]),
        builder: (context, _) {
          final groups = PendingGroups(scope.pending.all);
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: _StatusPanel(coordinator: coordinator, total: scope.pending.all.length),
                ),
              ),
              if (groups.isEmpty)
                const SliverPadding(
                  padding: EdgeInsets.all(16),
                  sliver: SliverToBoxAdapter(
                    child: Surface(
                      child: EmptyState(
                        icon: LucideIcons.cloudCheck,
                        title: 'Nada aguardando envio',
                        message: 'Tudo o que você registrou já está no servidor.',
                      ),
                    ),
                  ),
                ),
              _Section(title: 'Parados', items: groups.stopped),
              _Section(title: 'Conflitos', items: groups.conflicts),
              _Section(title: 'Na fila', items: groups.queued),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          );
        },
      ),
    );
  }
}

/// Uma parte com título e contagem; as linhas nascem sob demanda dentro da caixa.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.items});

  final String title;
  final List<PendingItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: SectionBlock(title: title, count: items.length, child: const SizedBox.shrink()),
          ),
          DecoratedSliver(
            decoration: BoxDecoration(
              color: AppColors.cartao,
              borderRadius: BorderRadius.circular(AppRadii.surface),
              border: Border.all(color: AppColors.divisoria),
            ),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, i) => SyncJobTile(
                key: ValueKey(items[i].localId),
                item: items[i],
                showRecordedAt: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Último envio, situação do envio e o botão. A situação vai escrita.
class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.coordinator, required this.total});

  final SyncCoordinator? coordinator;
  final int total;

  static String situation(SyncActivity? activity, int total) => switch (activity) {
    SyncActivity.syncing => 'Enviando agora',
    SyncActivity.offline => 'Sem sinal',
    SyncActivity.error => 'O servidor não respondeu',
    _ => total == 0 ? 'Tudo enviado' : 'Aguardando o próximo envio',
  };

  @override
  Widget build(BuildContext context) {
    final activity = coordinator?.activity;
    final last = coordinator?.lastUploadAt;
    final syncing = activity == SyncActivity.syncing;
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailLine(label: 'Aguardando', value: total == 0 ? 'Nada' : '$total ${total == 1 ? 'envio' : 'envios'}'),
          DetailLine(label: 'Situação', value: situation(activity, total)),
          DetailLine(
            label: 'Último envio',
            value: last == null ? 'Nenhum desde que o app abriu' : SyncJobTile.recordedAtText(last),
          ),
          if (activity == SyncActivity.offline) ...[
            const SizedBox(height: 8),
            const AppAlert(
              kind: AlertKind.warning,
              message: 'Sem sinal. O que você registrou fica guardado e sobe quando o sinal voltar.',
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: coordinator == null || syncing ? null : () => coordinator!.sync(),
            icon: syncing && animate
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(LucideIcons.cloudUpload, size: 16),
            label: Text(syncing ? 'Enviando' : 'Enviar agora'),
          ),
        ],
      ),
    );
  }
}
