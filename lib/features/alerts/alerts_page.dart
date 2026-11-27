import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/data/paged_list.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../common/paged_footer.dart';
import '../field/field_page.dart';
import 'alert_models.dart';
import 'alert_tile.dart';
import 'alerts_controller.dart';
import 'alerts_repository.dart';

/// A lista de alertas (`AlertasPage` e `PainelAlertas` do web, que no celular
/// ocupam a tela toda): abertos, 20 por página, agrupados por tipo a partir de
/// 3, com "Marcar todos como lidos" e a opção de ver os já resolvidos.
class AlertsPage extends StatefulWidget {
  const AlertsPage({
    super.key,
    required this.repository,
    required this.controller,
    this.openField,
  });

  /// O sino monta os dois com o cliente e o controle do app; os testes passam os deles.
  final AlertsRepository repository;
  final AlertsController controller;

  /// Troca nos testes; em produção abre a ficha do talhão.
  final void Function(BuildContext context, int fieldId)? openField;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  late final AlertsRepository _repo;
  late final AlertsController _controller;
  late PagedList<Alert> _list;
  bool _ready = false;
  bool _withHistory = false;
  bool _markingAll = false;

  /// Alertas que a pessoa acabou de marcar: a lista mostra como lidos sem recarregar.
  final _readNow = <int>{};
  int? _markedAll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.repository;
    _controller = widget.controller;
    _list = _newList()..refresh();
  }

  PagedList<Alert> _newList() =>
      PagedList((page) => _repo.listPage(page, includeResolved: _withHistory));

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  bool _isRead(Alert a) => a.read || _readNow.contains(a.id);

  Future<void> _markRead(Alert alert) async {
    if (_isRead(alert)) return;
    final toast = AppToast.of(context);
    setState(() => _readNow.add(alert.id));
    try {
      await _controller.markRead(alert.id);
    } on Object {
      if (mounted) setState(() => _readNow.remove(alert.id));
      toast.show(
        'Não foi possível marcar como lido',
        kind: ToastKind.error,
        description: 'Tente de novo em instantes.',
      );
    }
  }

  void _open(Alert alert) {
    _markRead(alert);
    final id = alert.fieldId;
    if (id == null) return;
    final open = widget.openField;
    if (open != null) {
      open(context, id);
    } else {
      Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => FieldPage(fieldId: id)));
    }
  }

  Future<void> _markAll() async {
    final toast = AppToast.of(context);
    setState(() => _markingAll = true);
    try {
      final updated = await _controller.markAllRead();
      if (!mounted) return;
      _markedAll = updated;
      await _list.refresh();
    } on Object {
      toast.show(
        'Não foi possível marcar como lidos',
        kind: ToastKind.error,
        description: 'Tente de novo em instantes.',
      );
    }
    if (mounted) setState(() => _markingAll = false);
  }

  void _toggleHistory(bool value) {
    setState(() {
      _withHistory = value;
      _readNow.clear();
      _list.dispose();
      _list = _newList()..refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const BrandTitle()),
      body: ListenableBuilder(
        listenable: Listenable.merge([_list, _controller]),
        builder: (context, _) => RefreshIndicator(
          color: AppColors.marca,
          onRefresh: () async {
            await _controller.refreshCount();
            await _list.refresh();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const PageHeader(title: 'Alertas'),
              const SizedBox(height: 24),
              _body(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final items = _list.items;
    final unread = items.where((a) => !_isRead(a) && !a.resolved).length;
    final hasUnread = _controller.unread > 0 || unread > 0;
    final error = _list.error;

    Widget content;
    if (_list.isFirstLoad ||
        (_list.loading && items.isEmpty && error == null)) {
      content = const _AlertsSkeleton();
    } else if (error != null && items.isEmpty) {
      content = isNetworkError(error)
          ? EmptyState(
              icon: LucideIcons.wifiOff,
              title: 'Sem conexão',
              message:
                  'Os alertas vêm do servidor. Conecte-se e tente de novo.',
              action: OutlinedButton(
                onPressed: _list.refresh,
                child: const Text('Tentar de novo'),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: AppAlert(
                message: errorText(
                  error,
                  'Não foi possível carregar os alertas.',
                ),
                actionLabel: 'Tentar de novo',
                onAction: _list.refresh,
              ),
            );
    } else if (items.isEmpty) {
      content = EmptyState(
        icon: LucideIcons.bellOff,
        title: 'Nenhum alerta',
        message: _withHistory ? 'Ainda não houve nenhum alerta na sua conta.' : 'Nada precisa da sua atenção agora. Ative a opção acima para ver os que já foram resolvidos.',
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, entry) in groupAlerts(items).indexed) ...[
            if (i > 0) const Divider(),
            if (entry.group != null)
              AlertGroupTile(
                type: entry.type!,
                alerts: entry.group!,
                isRead: _isRead,
                onOpen: _open,
              )
            else
              AlertTile(
                alert: entry.single!,
                read: _isRead(entry.single!),
                onOpen: _open,
              ),
          ],
          const Divider(),
          PagedFooter<Alert>(list: _list, noun: 'alertas'),
        ],
      );
    }

    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceTitle(
            _withHistory ? 'Todos os alertas' : 'Alertas abertos',
            trailing: _list.total > 0 || items.isNotEmpty
                ? Text(
                    '${_list.total}',
                    style: texts.titleMedium?.copyWith(
                      color: AppColors.textoSecundario,
                    ),
                  )
                : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              spacing: 12,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: _markedAll != null && !hasUnread
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.check,
                                size: 16,
                                color: AppColors.sucessoForte,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _markedAll == 1
                                    ? '1 alerta marcado como lido'
                                    : '$_markedAll alertas marcados como lidos',
                                style: texts.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            unread == 0 && _controller.unread == 0
                                ? 'Tudo lido'
                                : (_controller.unread == 1
                                      ? '1 não lido'
                                      : '${_controller.unread} não lidos'),
                            style: texts.bodySmall?.copyWith(
                              color: AppColors.textoSecundario,
                            ),
                          ),
                  ),
                ),
                if (hasUnread)
                  OutlinedButton.icon(
                    onPressed: _markingAll ? null : _markAll,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(LucideIcons.checkCheck, size: 18),
                    label: const Text('Marcar todos como lidos'),
                  ),
              ],
            ),
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Mostrar também os já resolvidos'),
            value: _withHistory,
            onChanged: _toggleHistory,
          ),
          const Divider(),
          content,
        ],
      ),
    );
  }
}

class _AlertsSkeleton extends StatelessWidget {
  const _AlertsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carregando alertas',
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Skeleton(height: 48),
            SizedBox(height: 12),
            Skeleton(height: 48),
            SizedBox(height: 12),
            Skeleton(height: 48),
          ],
        ),
      ),
    );
  }
}
