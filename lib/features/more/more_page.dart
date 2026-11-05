import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/sync/sync_job.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../agenda/agenda_widgets.dart' show pluralize;
import '../library/library_page.dart';
import '../profile/profile_page.dart';
import '../reports/reports_page.dart';
import '../settings/settings_page.dart';

/// Aba Mais: o que se usa de vez em quando.
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  static String _unsentMessage(int visits, List<SyncJob> jobs) {
    if (jobs.isEmpty) {
      return visits == 0
          ? 'Os dados guardados neste aparelho serão apagados.'
          : visits == 1
              ? 'Há 1 visita ainda não enviada. Se sair agora, ela será perdida.'
              : 'Há $visits visitas ainda não enviadas. Se sair agora, elas serão perdidas.';
    }
    final operations = jobs.where((j) => j.kind == SyncKinds.createOperation).length;
    final finalizations = jobs.length - operations;
    final parts = [
      if (visits > 0) '$visits ${pluralize(visits, 'visita', 'visitas')}',
      if (operations > 0) '$operations ${pluralize(operations, 'operação agendada', 'operações agendadas')}',
      if (finalizations > 0) '$finalizations ${pluralize(finalizations, 'finalização de visita', 'finalizações de visita')}',
    ];
    final total = visits + jobs.length;
    return 'Há ${parts.join(', ')} ainda não ${total == 1 ? 'enviada' : 'enviadas'}. '
        'Se sair agora, ${total == 1 ? 'ela será perdida' : 'elas serão perdidas'}.';
  }

  /// Único "Sair" do app. Avisa das visitas ainda não enviadas.
  Future<void> _signOut(BuildContext context) async {
    final scope = AppScope.of(context);
    final unsent = scope.visits.items.length;
    final jobs = scope.syncQueue.items;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sair do app?',
      message: _unsentMessage(unsent, jobs),
      confirmLabel: 'Sair',
      destructive: true,
    );
    if (!confirmed) return;
    await scope.visits.clear();
    await scope.syncQueue.clear();
    await scope.agenda.clear();
    await scope.auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PageHeader(title: 'Mais'),
        const SizedBox(height: 24),
        Surface(
          child: RowList(
            children: [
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
