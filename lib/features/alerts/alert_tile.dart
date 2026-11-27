import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/status_badge.dart';
import 'alert_models.dart';
import 'alert_style.dart';

/// Quadrado de 32 px com o ícone do tipo: vermelho claro se urgente, âmbar se atenção.
class _TypeIcon extends StatelessWidget {
  const _TypeIcon({required this.type, required this.urgent});

  final AlertType type;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        margin: const EdgeInsets.only(top: 2),
        decoration: BoxDecoration(
          color: urgent ? AppColors.erroClaro : AppColors.alertaClaro,
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
        child: Icon(
          alertIcon(type),
          size: 16,
          color: urgent ? AppColors.erroForte : AppColors.alertaForte,
        ),
      ),
    );
  }
}

/// Um alerta em duas linhas (`ItemAlerta` do web): o que e onde, depois o dado
/// que decide. A linha toda é o botão, com 44 px no mínimo.
class AlertTile extends StatelessWidget {
  const AlertTile({
    super.key,
    required this.alert,
    required this.read,
    required this.onOpen,
    this.indented = false,
  });

  final Alert alert;
  final bool read;
  final ValueChanged<Alert> onOpen;
  final bool indented;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final urgent = alert.severity == AlertSeverity.high;
    final detail = alert.detail;
    final tappable = !alert.resolved && (alert.hasDestination || !read);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: EdgeInsets.fromLTRB(indented ? 40 : 16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TypeIcon(type: alert.type, urgent: urgent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // "Não lido" só para o leitor de tela (`sr-only` no web): a cor e o peso já dizem.
                  Semantics(
                    label:
                        '${read ? '' : 'Não lido, '}${alert.type.label}, ${alert.fieldLabel}',
                    excludeSemantics: true,
                    child: Text(
                      '${alert.type.label}, ${alert.fieldLabel}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: texts.bodyLarge?.copyWith(
                        fontWeight: read ? FontWeight.w400 : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: texts.bodySmall?.copyWith(
                        color: AppColors.textoSecundario,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (alert.resolved)
                  const StatusBadge('Resolvido', tone: BadgeTone.success)
                else
                  StatusBadge(
                    alert.severity.label,
                    tone: urgent ? BadgeTone.danger : BadgeTone.warning,
                  ),
                if (alert.shortDay.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    alert.shortDay,
                    style: texts.labelMedium?.copyWith(
                      color: AppColors.textoSecundario,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
    final tile = ColoredBox(
      color: alert.resolved ? AppColors.apoio60 : Colors.transparent,
      child: tappable ? InkWell(onTap: () => onOpen(alert), child: row) : row,
    );
    return Semantics(container: true, child: tile);
  }
}

/// Muitos do mesmo tipo numa linha só ("3 operações atrasadas"), que abre para
/// mostrar cada um. Diz onde (os talhões), quantos faltam ler e a pior gravidade.
class AlertGroupTile extends StatefulWidget {
  const AlertGroupTile({
    super.key,
    required this.type,
    required this.alerts,
    required this.isRead,
    required this.onOpen,
  });

  final AlertType type;
  final List<Alert> alerts;
  final bool Function(Alert) isRead;
  final ValueChanged<Alert> onOpen;

  @override
  State<AlertGroupTile> createState() => _AlertGroupTileState();
}

class _AlertGroupTileState extends State<AlertGroupTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final s = summarizeGroup(widget.alerts);
    final unread = widget.alerts.where((a) => !widget.isRead(a)).length;
    final names =
        s.names.join(', ') + (s.remaining > 0 ? ' e mais ${s.remaining}' : '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TypeIcon(type: widget.type, urgent: s.urgent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${widget.alerts.length} ${widget.type.plural}',
                            style: texts.bodyLarge?.copyWith(
                              fontWeight: unread > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          Text(
                            names,
                            style: texts.bodySmall?.copyWith(
                              color: AppColors.textoSecundario,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusBadge(
                              s.urgent
                                  ? AlertSeverity.high.label
                                  : AlertSeverity.medium.label,
                              tone: s.urgent
                                  ? BadgeTone.danger
                                  : BadgeTone.warning,
                            ),
                            const SizedBox(width: 8),
                            AnimatedRotation(
                              turns: _open ? 0.5 : 0,
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
                              curve: const Cubic(0.23, 1, 0.32, 1),
                              child: const Icon(
                                LucideIcons.chevronDown,
                                size: 16,
                                color: AppColors.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                        if (unread > 0)
                          Text(
                            unread == 1 ? '1 não lido' : '$unread não lidos',
                            style: texts.bodySmall?.copyWith(
                              color: AppColors.textoSecundario,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_open)
          for (final a in widget.alerts) ...[
            const Divider(),
            AlertTile(
              alert: a,
              read: widget.isRead(a),
              onOpen: widget.onOpen,
              indented: true,
            ),
          ],
      ],
    );
  }
}
