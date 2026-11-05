import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/sent_toast_listener.dart';
import '../assistant/assistant_page.dart';
import '../field/fields_page.dart';
import '../more/more_page.dart';
import '../registers/registers_page.dart';
import 'home_page.dart';

/// Abas principais do app.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  static const _pages = <Widget>[
    HomePage(),
    FieldsPage(),
    RegistersPage(),
    _TabPage(child: AssistantPage()),
    _TabPage(child: MorePage()),
  ];

  int _aba = 0;

  /// Cada aba carrega no primeiro toque e depois fica guardada: abrir o app não
  /// chama o servidor por telas que a pessoa ainda não pediu.
  final _opened = <int>{0};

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
    scope.syncQueue.sync();
  }

  @override
  Widget build(BuildContext context) {
    return SentToastListener(
      child: Scaffold(
        body: IndexedStack(
          index: _aba,
          children: [
            for (final (index, page) in _pages.indexed)
              if (_opened.contains(index)) page else const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _aba,
          onDestinationSelected: (i) => setState(() {
            _aba = i;
            _opened.add(i);
          }),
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
              icon: Icon(LucideIcons.users),
              label: 'Cadastros',
            ),
            NavigationDestination(
              icon: Icon(LucideIcons.messageCircle),
              label: 'Assistente',
            ),
            NavigationDestination(
              icon: Icon(LucideIcons.ellipsis),
              label: 'Mais',
            ),
          ],
        ),
      ),
    );
  }
}

/// Aba sem cabeçalho próprio: recebe o mesmo cabeçalho das outras.
class _TabPage extends StatelessWidget {
  const _TabPage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const BrandTitle()),
      body: child,
    );
  }
}
