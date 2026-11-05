import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../profile/profile_page.dart';
import '../settings/settings_page.dart';

/// Aba Mais: o que se usa de vez em quando. Relatórios e Biblioteca entram aqui.
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  Future<void> _signOut(BuildContext context) async {
    final auth = AppScope.of(context).auth;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sair do SafraLogic?',
      message: 'Visitas ainda não enviadas continuam guardadas neste aparelho.',
      confirmLabel: 'Sair',
    );
    if (confirmed) await auth.logout();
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
