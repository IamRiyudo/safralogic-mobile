import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../field/fields_page.dart';
import '../more/more_page.dart';
import 'home_page.dart';

/// Abas principais do app. Cadastros e Assistente entram com as telas deles.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Ao voltar para o app (ex.: depois de sair da área sem sinal), envia o que
  /// está pendente e atualiza a agenda.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final scope = AppScope.of(context);
    scope.visits.sync().then((_) => scope.agenda.refresh());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _aba,
        children: const [HomePage(), FieldsPage(), MorePage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _aba,
        onDestinationSelected: (i) => setState(() => _aba = i),
        // Um ícone de traço só nos dois estados: o ativo muda de cor pelo tema
        // (`navigationBarTheme`), como no `Sidebar.tsx`.
        destinations: const [
          NavigationDestination(
            icon: Icon(LucideIcons.calendarDays),
            label: 'Agendamento',
          ),
          NavigationDestination(
            icon: Icon(LucideIcons.landPlot),
            label: 'Talhões',
          ),
          NavigationDestination(
            icon: Icon(LucideIcons.ellipsis),
            label: 'Mais',
          ),
        ],
      ),
    );
  }
}
