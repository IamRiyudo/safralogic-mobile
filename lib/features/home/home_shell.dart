import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../alerts/alerts_bell.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/sent_toast_listener.dart';
import '../assistant/assistant_page.dart';
import '../field/fields_page.dart';
import '../more/more_page.dart';
import '../registers/registers_page.dart';
import 'app_bottom_bar.dart';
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

  /// Ao voltar para o app (ex.: depois de sair da área sem sinal), o motor envia o
  /// que está pendente e baixa o que mudou.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final scope = AppScope.of(context);
    scope.coordinator?.sync();
    scope.alerts?.refreshCount();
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
        bottomNavigationBar: AppBottomBar(
          selectedIndex: _aba,
          onSelected: (i) => setState(() {
            _aba = i;
            _opened.add(i);
          }),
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
      appBar: AppBar(title: const BrandTitle(), actions: const [AlertsBell()]),
      body: child,
    );
  }
}
