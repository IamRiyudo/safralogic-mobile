import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';

/// Configurações: só o que vale no celular. O modo compacto e o menu lateral
/// do web não têm função aqui.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PageHeader(title: 'Configurações'),
            const SizedBox(height: 24),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SurfaceTitle('Preferências deste aparelho'),
                  ListenableBuilder(
                    listenable: settings,
                    builder: (context, _) => SwitchListTile(
                      title: const Text('Redução de animações'),
                      subtitle: const Text(
                        'Desliga transições e animações, independente da '
                        'preferência do sistema.',
                      ),
                      value: settings.reducedMotion,
                      onChanged: settings.setReducedMotion,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
