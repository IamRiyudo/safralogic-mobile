import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'cycle_models.dart';
import 'cycle_result_page.dart';
import 'cycle_results_repository.dart';
import 'cycles_repository.dart';

/// Aba Safras da ficha do talhão (`PainelCiclo` do web): iniciar, encerrar e
/// o histórico. Grava no aparelho e sobe depois; o servidor decide (uma safra
/// ativa por talhão) e uma recusa fica na fila de envio.
class CyclesTab extends StatefulWidget {
  const CyclesTab({
    super.key,
    required this.fieldId,
    required this.culture,
    this.fieldArea,
    this.repository,
    this.results,
    this.onChanged,
  });

  final int fieldId;

  /// Área do talhão em hectares: limita a área colhida no lançamento da colheita.
  final double? fieldArea;

  /// Troca nos testes; por padrão lê o resultado e o comparativo da API do app.
  final CycleResultsRepository? results;

  /// Cultura atual do talhão: sem ela o servidor recusa iniciar a safra (422).
  final String? culture;

  /// Troca nos testes; por padrão usa a API do app.
  final CyclesRepository? repository;

  /// Avisa que uma safra começou ou terminou (a ficha atualiza visitas e operações).
  final VoidCallback? onChanged;

  @override
  State<CyclesTab> createState() => _CyclesTabState();
}

class _CyclesTabState extends State<CyclesTab> {
  CyclesRepository? _repo;
  List<Cycle>? _cycles;
  List<CycleResult>? _comparison;
  Object? _comparisonError;
  Object? _loadError;
  String? _actionError;
  bool _busy = false;

  CyclesRepository get _repository => _repo ??= widget.repository ?? CyclesRepository(AppScope.of(context).local);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cycles == null && _loadError == null) _load();
  }

  /// A API para o resultado: nos testes sem escopo, o comparativo não aparece.
  CycleResultsRepository? get _results {
    final given = widget.results;
    if (given != null) return given;
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    return scope == null ? null : CycleResultsRepository(scope.api.dio);
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final list = await _repository.ofField(widget.fieldId);
      if (!mounted) return;
      setState(() => _cycles = list);
      if (list.length >= 2) _loadComparison();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    }
  }

  /// O comparativo vem do servidor (que faz a conta); sem sinal, só ele some e avisa.
  Future<void> _loadComparison() async {
    final repo = _results;
    if (repo == null) return;
    setState(() {
      _comparison = null;
      _comparisonError = null;
    });
    try {
      final list = await repo.ofField(widget.fieldId);
      if (!mounted) return;
      setState(() => _comparison = list);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _comparisonError = e);
    }
  }

  Future<void> _openResult(Cycle cycle) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CycleResultPage(
          cycle: cycle,
          fieldId: widget.fieldId,
          fieldArea: widget.fieldArea,
          cycles: _repo,
          results: widget.results,
        ),
      ),
    );
    if (!mounted) return;
    final list = await _repository.ofField(widget.fieldId);
    if (!mounted) return;
    setState(() => _cycles = list);
    if (list.length >= 2) _loadComparison();
  }

  Cycle? get _active => _cycles?.where((c) => c.active).firstOrNull;

  Future<void> _start() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Iniciar safra',
      message: 'Iniciar uma nova safra de ${widget.culture} neste talhão? O nome e a data de início são gerados automaticamente.',
      confirmLabel: 'Iniciar safra',
    );
    if (!ok || !mounted) return;
    await _run(
      () => _repository.start(widget.fieldId),
      'Não foi possível iniciar a safra.',
      done: 'Safra iniciada',
    );
  }

  Future<void> _finish(Cycle cycle) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Encerrar safra',
      message: 'Encerrar ${cycle.name}? A data de colheita será a de hoje e a safra vai para o histórico.',
      confirmLabel: 'Encerrar safra',
    );
    if (!ok || !mounted) return;
    await _run(
      () => _repository.finish(cycle.id),
      'Não foi possível encerrar a safra.',
      done: 'Safra encerrada',
    );
  }

  Future<void> _run(Future<Cycle> Function() action, String fallback, {required String done}) async {
    setState(() {
      _busy = true;
      _actionError = null;
    });
    final toast = AppToast.of(context);
    try {
      final cycle = await action();
      toast.show(done, description: cycle.name);
      final list = await _repository.ofField(widget.fieldId);
      if (!mounted) return;
      setState(() {
        _cycles = list;
        _busy = false;
      });
      widget.onChanged?.call();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = errorText(e, fallback);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cycles = _cycles;
    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: errorText(_loadError!, 'Não deu para carregar as safras.'),
          actionLabel: 'Tentar de novo',
          onAction: _load,
        ),
      );
    }
    if (cycles == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Column(children: [Skeleton(height: 48), SizedBox(height: 12), Skeleton(height: 48)]),
      );
    }

    final active = _active;
    final hasCulture = (widget.culture ?? '').trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_actionError != null) ...[
                FormErrorAlert(message: _actionError!),
                const SizedBox(height: 12),
              ],
              if (active != null)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _finish(active),
                  icon: const Icon(LucideIcons.calendarCheck, size: 16),
                  label: Text(_busy ? 'Encerrando…' : 'Encerrar safra'),
                )
              else
                FilledButton.icon(
                  onPressed: _busy || !hasCulture ? null : _start,
                  icon: const Icon(LucideIcons.calendarPlus, size: 16),
                  label: Text(_busy ? 'Iniciando…' : 'Iniciar safra'),
                ),
              if (active == null && !hasCulture) ...[
                const SizedBox(height: 8),
                Text(
                  'Defina a cultura do talhão antes de iniciar a safra.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                ),
              ],
            ],
          ),
        ),
        const Divider(),
        if (cycles.isEmpty)
          EmptyState(
            icon: LucideIcons.sprout,
            title: 'Nenhuma safra ainda',
            message: hasCulture
                ? 'Inicie a safra atual para registrar visitas e operações.'
                : 'Sem cultura definida, o talhão não pode ter safra.',
          )
        else
          RowList(
            children: [
              for (final c in [...cycles]..sort(_activeFirst))
                ListRow(
                  title: c.name,
                  onTap: () => _openResult(c),
                  subtitle: c.active
                      ? 'Desde ${formatDate(c.startDate)}'
                      : '${formatDate(c.startDate)} a ${c.endDate == null ? 'sem data' : formatDate(c.endDate!)}',
                  leading: Icon(
                    LucideIcons.sprout,
                    size: 16,
                    color: c.active ? AppColors.marca : AppColors.textoSecundario,
                  ),
                  meta: Align(
                    alignment: Alignment.centerLeft,
                    child: StatusBadge(
                      c.active ? 'Em andamento' : 'Encerrada',
                      tone: c.active ? BadgeTone.success : BadgeTone.neutral,
                    ),
                  ),
                ),
            ],
          ),
        if (cycles.length >= 2 && _results != null) ..._comparisonSection(),
      ],
    );
  }

  List<Widget> _comparisonSection() {
    final texts = Theme.of(context).textTheme;
    final list = _comparison;
    final Widget content;
    if (_comparisonError != null) {
      content = Padding(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: errorText(_comparisonError!, 'Não deu para carregar o comparativo das safras.'),
          actionLabel: 'Tentar de novo',
          onAction: _loadComparison,
        ),
      );
    } else if (list == null) {
      content = const Padding(
        padding: EdgeInsets.all(16),
        child: Column(children: [Skeleton(height: 48), SizedBox(height: 12), Skeleton(height: 48)]),
      );
    } else if (list.length < 2) {
      return const [];
    } else {
      content = Column(
        children: [
          for (final r in list)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.divisoria))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(r.name, style: texts.titleMedium),
                  if ((r.culture ?? '').isNotEmpty)
                    Text(r.culture!, style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario)),
                  const SizedBox(height: 4),
                  DetailLine(
                    label: 'Produtividade',
                    value: r.productivityBagsPerHectare == null ? '—' : '${formatFixed(r.productivityBagsPerHectare!, 2)} sc/ha',
                  ),
                  DetailLine(
                    label: 'Custo por hectare',
                    value: r.costPerHectare == null ? '—' : formatMoney(r.costPerHectare!),
                  ),
                  DetailLine(label: 'Custo por saca', value: r.costPerBag == null ? '—' : formatMoney(r.costPerBag!)),
                  DetailLine(label: 'Receita', value: r.grossRevenue == null ? '—' : formatMoney(r.grossRevenue!)),
                  DetailLine(
                    label: 'Lucro',
                    value: r.operationalProfit == null ? '—' : formatMoney(r.operationalProfit!),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return [const SurfaceTitle('Comparar safras'), content];
  }

  static int _activeFirst(Cycle a, Cycle b) {
    if (a.active != b.active) return a.active ? -1 : 1;
    return b.startDate.compareTo(a.startDate);
  }
}
