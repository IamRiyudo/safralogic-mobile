import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/theme/app_colors.dart';
import 'alerts_page.dart';
import 'alerts_repository.dart';

/// O sino da barra do topo (`BotaoAlertas` do web, no cabeçalho do celular):
/// alvo de 44 px, ícone de 20 px e o número de não lidos num círculo de no
/// mínimo 20 px, "9+" a partir de 10. O número é lido como "3 alertas não
/// lidos"; a bolinha nunca vai sozinha (antipadrão 12).
class AlertsBell extends StatelessWidget {
  const AlertsBell({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.maybeOf(context);
    final controller = scope?.alerts;
    if (scope == null || controller == null) {
      return const _BellButton(unread: 0, onPressed: null);
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _BellButton(
        unread: controller.unread,
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => AlertsPage(
              repository: AlertsRepository(scope.api.dio),
              controller: controller,
            ),
          ),
        ),
      ),
    );
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.unread, required this.onPressed});

  final int unread;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final label = unread == 0
        ? 'Alertas'
        : 'Alertas, $unread ${unread == 1 ? 'não lido' : 'não lidos'}';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: SizedBox(
          width: 44,
          height: 44,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(LucideIcons.bell, size: 20, color: Colors.white),
                if (unread > 0)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 20,
                        minHeight: 20,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.erro,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: texts.labelMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
