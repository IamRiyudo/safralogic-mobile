import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/db/app_database.dart' show OutboxKinds;
import '../../core/sync/pending_sends.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../agenda/agenda_widgets.dart' show pluralize;
import '../library/library_page.dart';
import '../profile/profile_page.dart';
import '../reports/reports_page.dart';
import '../settings/settings_page.dart';
import '../stock/stock_page.dart';
import '../stock/stock_repository.dart';
import '../sync/pending_sends_page.dart';

/// Aba Mais: o que se usa de vez em quando.
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  /// O que ainda não subiu, escrito por tipo. Sair apagando perde tudo isso.
  static String _unsentMessage(List<PendingItem> pending) {
    if (pending.isEmpty) return 'Os dados guardados neste aparelho serão apagados.';
    int count(bool Function(PendingItem) test) => pending.where(test).length;
    final visits = count((i) => i.entity == 'visits' && i.kind == OutboxKinds.create);
    final operations = count((i) => i.entity == 'operations' && i.kind == OutboxKinds.create);
    final finalizations = count((i) => i.entity == 'visits' && i.kind == 'finalize');
    final others = pending.length - visits - operations - finalizations;
    final parts = [
      if (visits > 0) '$visits ${pluralize(visits, 'visita', 'visitas')}',
      if (operations > 0) '$operations ${pluralize(operations, 'operação agendada', 'operações agendadas')}',
      if (finalizations > 0) '$finalizations ${pluralize(finalizations, 'finalização de visita', 'finalizações de visita')}',
      if (others > 0) '$others ${pluralize(others, 'alteração', 'alterações')}',
    ];
    final total = pending.length;
    return 'Há ${parts.join(', ')} ainda não ${total == 1 ? 'enviada' : 'enviadas'}. '
        'Se sair agora, ${total == 1 ? 'ela será perdida' : 'elas serão perdidas'}.';
  }

  /// Único "Sair" do app. Avisa do que ainda não foi enviado.
  Future<void> _signOut(BuildContext context) async {
    final scope = AppScope.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sair do app?',
      message: _unsentMessage(scope.pending.all),
      confirmLabel: 'Sair',
      destructive: true,
    );
    if (!confirmed) return;
    await scope.wiper.wipe();
    await scope.auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final pending = AppScope.of(context).pending;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PageHeader(title: 'Mais'),
        const SizedBox(height: 24),
        Surface(
          child: RowList(
            children: [
              ListenableBuilder(
                listenable: pending,
                builder: (context, _) {
                  final total = pending.all.length;
                  return ListRow(
                    title: 'Aguardando envio',
                    subtitle: total == 0 ? 'Nada na fila' : '$total ${pluralize(total, 'envio', 'envios')}',
                    leading: const Icon(LucideIcons.cloudUpload, size: 20),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const PendingSendsPage()),
                    ),
                  );
                },
              ),
              ListRow(
                title: 'Estoque',
                leading: const Icon(LucideIcons.packageSearch, size: 20),
                onTap: () {
                  final scope = AppScope.of(context);
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => StockPage(
                        repository: StockRepository(scope.api.dio),
                        farms: () => scope.agenda.snapshot?.farms ?? const [],
                      ),
                    ),
                  );
                },
              ),
              ListRow(
                title: 'Relatórios',
                leading: const Icon(LucideIcons.fileText, size: 20),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const ReportsPage()),
                ),
              ),
              ListRow(
                title: 'Biblioteca agrícola',
                leading: const Icon(LucideIcons.bookOpen, size: 20),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const LibraryPage()),
                ),
              ),
              ListRow(
                title: 'Meu perfil',
                leading: const Icon(LucideIcons.user, size: 20),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const ProfilePage()),
                ),
              ),
              ListRow(
                title: 'Configurações',
                leading: const Icon(LucideIcons.settings, size: 20),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const SettingsPage()),
                ),
              ),
              ListRow(
                title: 'Sair',
                leading: const Icon(LucideIcons.logOut, size: 20),
                onTap: () => _signOut(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
