import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import '../field/field_form_page.dart';
import '../field/field_repository.dart';
import 'cycle_models.dart';
import 'cycle_pendencies.dart';
import 'cycle_results_repository.dart';
import 'cycles_repository.dart';
import 'expected_price_page.dart';
import 'harvest_form_page.dart';
import 'operation_cost_pages.dart';
import 'operation_cost_repository.dart';

const _dash = '—';

String _fixed(double? v, int places, [String suffix = '']) => v == null ? _dash : '${formatFixed(v, places)}$suffix';

/// Resultado econômico da safra (`ResultadoDaSafra` do web), em rótulo e valor,
/// um por linha. Número sem base de cálculo mostra traço; o motivo e a ação ficam
/// uma vez só, no bloco "Falta para fechar a conta". O servidor faz a conta, então
/// é preciso sinal para ver; a colheita e o custo se lançam mesmo sem sinal.
class CycleResultPage extends StatefulWidget {
  const CycleResultPage({
    super.key,
    required this.cycle,
    required this.fieldId,
    this.fieldArea,
    this.cycles,
    this.results,
    this.costs,
    this.fields,
  });

  final Cycle cycle;
  final int fieldId;
  final double? fieldArea;
  final CyclesRepository? cycles;
  final CycleResultsRepository? results;
  final OperationCostRepository? costs;
  final FieldRepository? fields;

  @override
  State<CycleResultPage> createState() => _CycleResultPageState();
}

class _CycleResultPageState extends State<CycleResultPage> {
  late Cycle _cycle = widget.cycle;
  CycleResult? _result;
  Object? _error;
  bool _wroteHere = false;

  /// Safra criada no aparelho que ainda não subiu: o servidor não a conhece.
  bool get _unsent => _cycle.id < 0;

  CycleResultsRepository get _results => widget.results ?? CycleResultsRepository(AppScope.of(context).api.dio);
  CyclesRepository get _cycles => widget.cycles ?? CyclesRepository(AppScope.of(context).local);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_result == null && _error == null && !_unsent) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await _results.result(_cycle.id);
      if (!mounted) return;
      setState(() => _result = r);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _open(Widget page) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(builder: (_) => page));
    if (saved != true || !mounted) return;
    final fresh = (await _cycles.ofField(widget.fieldId)).where((c) => c.id == _cycle.id).firstOrNull;
    if (!mounted) return;
    setState(() {
      _wroteHere = true;
      _result = null;
      if (fresh != null) _cycle = fresh;
    });
    _load();
  }

  void _act(Pendency p) => switch (p.kind) {
        PendencyKind.cost => _open(OperationCostListPage(cycle: _cycle, repository: widget.costs)),
        PendencyKind.harvest || PendencyKind.price => _openHarvest(),
        PendencyKind.expectedPrice => _open(ExpectedPricePage(cycle: _cycle, repository: widget.cycles)),
        PendencyKind.area => _editField(),
      };

  /// A área do talhão se corrige no formulário do talhão, como no web. Salvou,
  /// a conta é refeita.
  Future<void> _editField() async {
    final repo = widget.fields ?? FieldRepository(AppScope.of(context).local);
    final field = await repo.find(widget.fieldId);
    if (field == null || !mounted) return;
    final saved = await Navigator.of(context).push<Field>(
      MaterialPageRoute<Field>(builder: (_) => FieldFormPage(field: field, repository: widget.fields)),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _wroteHere = true;
      _result = null;
    });
    _load();
  }

  void _openHarvest() =>
      _open(HarvestFormPage(cycle: _cycle, fieldArea: widget.fieldArea, repository: widget.cycles));

  static const _actionLabels = {
    PendencyKind.cost: 'Informar custo',
    PendencyKind.harvest: 'Lançar colheita',
    PendencyKind.price: 'Informar preço',
    PendencyKind.expectedPrice: 'Informar preço esperado',
    PendencyKind.area: 'Editar talhão',
  };

  @override
  Widget build(BuildContext context) {
    final Widget body;
    final r = _result;
    if (_unsent) {
      body = const AppAlert(
        kind: AlertKind.info,
        message: 'Esta safra ainda não subiu ao servidor. O resultado aparece depois do envio.',
      );
    } else if (_error != null) {
      body = AppAlert(
        message: errorText(_error!, 'Não deu para calcular o resultado da safra.'),
        actionLabel: 'Tentar de novo',
        onAction: _load,
      );
    } else if (r == null) {
      body = const Surface(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [Skeleton(height: 20), SizedBox(height: 12), Skeleton(height: 20), SizedBox(height: 12), Skeleton(height: 20)],
        ),
      );
    } else {
      body = _content(r);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Resultado da safra')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          PageHeader(title: _cycle.name),
          const SizedBox(height: 24),
          if (_wroteHere && r != null) ...[
            const AppAlert(
              kind: AlertKind.info,
              message: 'Sua alteração foi salva no aparelho. O resultado só conta o que já subiu ao servidor.',
            ),
            const SizedBox(height: 16),
          ],
          body,
        ],
      ),
    );
  }

  Widget _content(CycleResult r) {
    final pendencies = pendenciesOf(r);
    final texts = Theme.of(context).textTheme;
    final readOnly = !_cycle.active;
    final hasHarvestPendency = pendencies.any((p) => p.kind == PendencyKind.harvest || p.kind == PendencyKind.price);
    final expected = r.expectedSalePricePerBag;
    final origin = switch (r.breakEvenPriceSource) {
      'EXPECTED' => expected == null ? null : 'com o preço esperado de ${formatMoney(expected)}',
      'HARVEST' => 'com o preço da colheita',
      _ => null,
    };
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pendencies.isNotEmpty) ...[
            const SurfaceTitle('Falta para fechar a conta'),
            for (final p in pendencies)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 3),
                          child: Icon(LucideIcons.circleAlert, size: 16, color: AppColors.alertaForte),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.title,
                                style: texts.bodyMedium?.copyWith(color: AppColors.alertaForte, fontWeight: FontWeight.w500),
                              ),
                              Text(p.effect, style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!readOnly && _actionLabels[p.kind] != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton(onPressed: () => _act(p), child: Text(_actionLabels[p.kind]!)),
                    ],
                  ],
                ),
              ),
            if (readOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'Safra encerrada: não dá mais para alterar o que falta.',
                  style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
                ),
              ),
          ],
          const SurfaceTitle('Resultado'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DetailLine(label: 'Custo total', value: r.totalCost == null ? _dash : formatMoney(r.totalCost!)),
                DetailLine(
                  label: 'Área da conta',
                  value: r.areaHectares == null
                      ? _dash
                      : '${formatNumber(r.areaHectares)} ha ${_cycle.harvestedAreaHectares != null ? 'colhidos' : 'do talhão'}',
                ),
                DetailLine(
                  label: 'Custo por hectare',
                  value: r.costPerHectare == null ? _dash : '${formatMoney(r.costPerHectare!)}/ha',
                ),
                DetailLine(label: 'Produtividade', value: _fixed(r.productivityBagsPerHectare, 2, ' sc/ha')),
                DetailLine(label: 'Custo por saca', value: r.costPerBag == null ? _dash : formatMoney(r.costPerBag!)),
                DetailLine(label: 'Receita bruta', value: r.grossRevenue == null ? _dash : formatMoney(r.grossRevenue!)),
                DetailLine(
                  label: 'Lucro operacional',
                  value: r.operationalProfit == null ? _dash : formatMoney(r.operationalProfit!),
                ),
                DetailLine(label: 'Lucratividade', value: _fixed(r.profitabilityPercent, 2, '%')),
                DetailLine(
                  label: 'Ponto de equilíbrio',
                  value: _fixed(r.breakEvenBagsPerHectare, 2, ' sc/ha'),
                  note: r.breakEvenBagsPerHectare == null ? null : origin,
                ),
                if (expected != null && r.salePricePerBag == null)
                  DetailLine(label: 'Preço esperado', value: formatMoney(expected)),
              ],
            ),
          ),
          if (!readOnly && expected != null && r.salePricePerBag == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OutlinedButton(
                onPressed: () => _open(ExpectedPricePage(cycle: _cycle, repository: widget.cycles)),
                child: const Text('Alterar preço'),
              ),
            ),
          if (!readOnly && r.harvestedBags != null && !hasHarvestPendency)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OutlinedButton(onPressed: _openHarvest, child: const Text('Corrigir colheita')),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Text(
              'Conta pela Embrapa (Circular Técnica 102)',
              style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
            ),
          ),
        ],
      ),
    );
  }
}
