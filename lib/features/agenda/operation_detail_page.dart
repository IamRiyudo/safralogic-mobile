import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../field/field_page.dart';
import '../cycles/operation_cost_pages.dart';
import '../operations/operation_form_page.dart';
import '../operations/operations_service.dart';
import '../operations/reschedule_sheet.dart';
import 'detail_widgets.dart';
import 'models.dart';
import 'operation_style.dart';

class OperationDetailPage extends StatefulWidget {
  const OperationDetailPage({
    super.key,
    required this.operation,
    this.showFieldButton = true,
  });

  final Operation operation;
  final bool showFieldButton;

  @override
  State<OperationDetailPage> createState() => _OperationDetailPageState();
}

class _OperationDetailPageState extends State<OperationDetailPage> {
  bool _salvando = false;
  String? _erro;
  VoidCallback? _retry;

  /// Concluir e reabrir precisam de conexão: o servidor confere as regras
  /// (por exemplo, não concluir duas vezes) e a agenda é atualizada em seguida.
  /// O erro fica na própria tela, em [AppAlert], com "Tentar de novo".
  Future<void> _mudarSituacao({
    required bool concluir,
    bool confirmar = true,
  }) async {
    final o = widget.operation;
    if (confirmar) {
      final confirmou = await showConfirmDialog(
        context,
        title: concluir
            ? 'Concluir ${o.type.label.toLowerCase()}?'
            : 'Reabrir operação?',
        message: concluir
            ? 'A operação será marcada como concluída e sairá da agenda.'
            : 'A operação volta a ficar pendente na agenda.',
        confirmLabel: concluir ? 'Concluir' : 'Reabrir',
      );
      if (!confirmou || !mounted) return;
    }

    final scope = AppScope.of(context);
    final navigator = Navigator.of(context);
    final toast = AppToast.of(context);
    _retry = () => _mudarSituacao(concluir: concluir, confirmar: false);
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final service = OperationsService(scope.local, scope.api.dio);
      await (concluir ? service.finalize(o.id) : service.reopen(o.id));
      toast.show(concluir ? 'Operação finalizada' : 'Operação reaberta', description: o.type.label);
      if (mounted) navigator.pop();
    } on Object {
      _falhou('Não foi possível salvar a mudança. Tente de novo.');
    }
  }

  /// Editar abre o formulário; salvo, a agenda já foi atualizada e esta tela,
  /// que mostrava a versão antiga, fecha.
  Future<void> _editar() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OperationFormPage(operation: widget.operation),
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop();
  }

  /// O custo vale também para operação concluída: troca só o custo, sem reabrir.
  Future<void> _custo() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OperationCostFormPage(
          operationId: widget.operation.id,
          title: widget.operation.type.label,
          currentCost: widget.operation.cost,
        ),
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _reagendar() async {
    final saved = await showRescheduleSheet(context, widget.operation);
    if (saved && mounted) Navigator.of(context).pop();
  }

  Future<void> _excluir({bool confirmar = true}) async {
    final o = widget.operation;
    if (confirmar) {
      final confirmou = await showConfirmDialog(
        context,
        title: 'Excluir ${o.type.label.toLowerCase()}?',
        message: 'A operação será apagada da agenda e do talhão. Isso não pode ser desfeito.',
        confirmLabel: 'Excluir',
        destructive: true,
      );
      if (!confirmou || !mounted) return;
    }
    final scope = AppScope.of(context);
    final navigator = Navigator.of(context);
    final toast = AppToast.of(context);
    _retry = () => _excluir(confirmar: false);
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await OperationsService(scope.local, scope.api.dio).delete(o.id);
      toast.show('Operação excluída', description: o.type.label);
      if (mounted) navigator.pop();
    } catch (e) {
      _falhou(errorText(e, 'Não foi possível excluir a operação. Tente de novo.'));
    }
  }

  void _falhou(String message) {
    if (!mounted) return;
    setState(() {
      _salvando = false;
      _erro = message;
    });
  }

  /// "Hoje, 05/11/2026" quando o dia tem nome próprio; senão só a data.
  String _dateText(DateTime date) {
    final relative = relativeDay(date);
    final named = const {'Hoje', 'Amanhã', 'Ontem'}.contains(relative);
    return named ? '$relative, ${formatDate(date)}' : formatDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final agenda = AppScope.of(context).agenda;
    final o = widget.operation;
    final field = agenda.field(o.fieldId);
    final farm = field == null ? null : agenda.farm(field.farmId);
    final texts = Theme.of(context).textTheme;

    final harvest = o.type == OperationType.harvesting;
    final whatLines = detailLines(
      harvest
          ? [
              ('Variedade', o.cropVariety),
              (
                'Estimativa',
                o.estimatedYield == null
                    ? null
                    : '${formatNumber(o.estimatedYield)} sc/ha',
              ),
              (
                'Umidade do grão',
                o.grainMoisture == null
                    ? null
                    : '${formatNumber(o.grainMoisture)}%',
              ),
              ('Destino', o.destination),
            ]
          : [('Produto', o.productDescription), ('Dosagem', o.dosage)],
    );
    final doneLines = detailLines([
      ('Área', o.area == null ? null : '${formatNumber(o.area)} ha'),
      ('Equipamento', o.equipment),
      ('Operador', o.operator),
      ('Custo', o.cost == null ? null : formatMoney(o.cost!)),
    ]);

    return Scaffold(
      appBar: AppBar(title: const Text('Operação')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Surface(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.apoio,
                    borderRadius: BorderRadius.circular(AppRadii.button),
                  ),
                  child: Icon(
                    o.type.icon,
                    size: 20,
                    color: AppColors.textoSecundario,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          o.type.label,
                          style: texts.titleLarge,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 6),
                      o.pending
                          ? const StatusBadge(
                              'Pendente',
                              tone: BadgeTone.warning,
                              icon: LucideIcons.clock,
                            )
                          : const StatusBadge(
                              'Concluída',
                              tone: BadgeTone.success,
                              icon: LucideIcons.circleCheck,
                            ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Onde',
            padded: false,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...detailLines([
                      ('Fazenda', farm?.name),
                      ('Talhão', field?.identification),
                    ]),
                    if (field == null)
                      const DetailLine(
                        label: 'Talhão',
                        value: 'Não encontrado neste aparelho',
                      ),
                  ],
                ),
              ),
              if (widget.showFieldButton && field != null) ...[
                const Divider(),
                ListRow(
                  title: 'Abrir ficha do talhão',
                  leading: const Icon(
                    LucideIcons.landPlot,
                    size: 16,
                    color: AppColors.textoSecundario,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FieldPage(fieldId: field.id),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Quando',
            children: detailLines([
              ('Data', _dateText(o.date)),
              ('Hora', shortTime(o.time)),
            ]),
          ),
          if (whatLines.isNotEmpty) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: harvest ? 'Colheita' : 'Produto',
              children: whatLines,
            ),
          ],
          if (doneLines.isNotEmpty) ...[
            const SizedBox(height: 16),
            DetailGroup(title: 'Execução', children: doneLines),
          ],
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Ações',
            padded: false,
            children: [
              if (o.pending) ...[
                ListRow(
                  title: 'Editar operação',
                  leading: const Icon(LucideIcons.pencil, size: 16, color: AppColors.textoSecundario),
                  onTap: _salvando ? null : _editar,
                ),
                const Divider(),
                ListRow(
                  title: 'Reagendar',
                  leading: const Icon(LucideIcons.calendarClock, size: 16, color: AppColors.textoSecundario),
                  onTap: _salvando ? null : _reagendar,
                ),
                const Divider(),
              ],
              ListRow(
                title: o.cost == null ? 'Informar custo' : 'Alterar custo',
                leading: const Icon(LucideIcons.wallet, size: 16, color: AppColors.textoSecundario),
                onTap: _salvando ? null : _custo,
              ),
              const Divider(),
              ListRow(
                title: 'Excluir operação',
                leading: const Icon(LucideIcons.trash2, size: 16, color: AppColors.erroForte),
                onTap: _salvando ? null : _excluir,
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _Footer(
        error: _erro,
        onRetry: _salvando ? null : _retry,
        child: o.pending
            ? FilledButton.icon(
                onPressed: _salvando
                    ? null
                    : () => _mudarSituacao(concluir: true),
                icon: _salvando
                    ? const _Spinner()
                    : const Icon(LucideIcons.circleCheck, size: 18),
                label: Text(_salvando ? 'Salvando' : 'Concluir operação'),
              )
            : FilledButton.icon(
                onPressed: _salvando
                    ? null
                    : () => _mudarSituacao(concluir: false),
                icon: _salvando
                    ? const _Spinner()
                    : const Icon(LucideIcons.rotateCcw, size: 18),
                label: Text(_salvando ? 'Salvando' : 'Reabrir operação'),
              ),
      ),
    );
  }
}

/// Rodapé fixo (`border-t px-5 py-4` do `ModalPadrao`): o erro de salvar fica
/// aqui, sempre à vista, junto do botão que o causou.
class _Footer extends StatelessWidget {
  const _Footer({required this.child, this.error, this.onRetry});

  final Widget child;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.cartao,
        border: Border(top: BorderSide(color: AppColors.divisoria)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null) ...[
                AppAlert(
                  message: message,
                  actionLabel: 'Tentar de novo',
                  onAction: onRetry,
                ),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
  }
}
