import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data/paged_list.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'calculator_reading.dart';
import 'calculator_repository.dart';
import 'calculator_share.dart';
import 'pdf_preview_page.dart';

/// Cálculos gravados do talhão: lidos do aparelho (20 por página, do mais
/// recente ao mais antigo), com PDF por cálculo, CSV do talhão e exclusão. Com
/// sinal, o PDF e o CSV vêm do servidor (oficiais); sem sinal, o aparelho monta
/// uma prévia do PDF e o CSV, e a tela avisa.
class CalculatorHistoryPage extends StatefulWidget {
  const CalculatorHistoryPage({super.key, required this.fieldId});

  final int fieldId;

  @override
  State<CalculatorHistoryPage> createState() => _CalculatorHistoryPageState();
}

class _CalculatorHistoryPageState extends State<CalculatorHistoryPage> {
  CalculatorRepository? _repository;
  PagedList<SavedCalculation>? _list;
  bool _exporting = false;
  String? _actionError;
  StreamSubscription<void>? _changes;
  Timer? _debounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repository != null) return;
    final repository = CalculatorRepository.of(context);
    _repository = repository;
    _list = PagedList<SavedCalculation>((page) => repository.history(widget.fieldId, page))..refresh();
    // Cálculo que sobe ou desce de outro aparelho muda no banco: a lista relê.
    _changes = repository.changes.listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () => _list?.refresh());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _changes?.cancel();
    _list?.dispose();
    super.dispose();
  }

  Future<void> _exportCsv(BuildContext buttonContext) async {
    setState(() {
      _exporting = true;
      _actionError = null;
    });
    try {
      final file = await _repository!.csv(widget.fieldId);
      if (!buttonContext.mounted) return;
      if (file.onDevice) {
        AppToast.of(buttonContext).show(
          'Sem sinal: o CSV foi montado no aparelho, do histórico daqui. O arquivo oficial sai do servidor quando houver sinal.',
        );
      }
      await shareBytes(
        buttonContext,
        bytes: file.bytes,
        fileName: file.onDevice
            ? 'calculos-talhao-${widget.fieldId}-gerado-no-aparelho.csv'
            : 'calculos-talhao-${widget.fieldId}.csv',
        mimeType: 'text/csv',
      );
    } on Exception catch (e) {
      if (mounted) setState(() => _actionError = errorText(e, 'Não foi possível exportar o CSV. Tente de novo.'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete(SavedCalculation calculation) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Excluir cálculo do histórico',
      message:
          'O registro de ${calculation.methodLabel} sai do histórico do talhão e não pode ser recuperado.',
      confirmLabel: 'Excluir cálculo',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _actionError = null);
    try {
      await _repository!.delete(calculation.id);
      await _list!.refresh();
    } on Exception catch (e) {
      if (mounted) setState(() => _actionError = errorText(e, 'Não foi possível excluir o cálculo.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list!;
    return Scaffold(
      appBar: AppBar(title: const Text('Histórico de cálculos')),
      body: ListenableBuilder(
        listenable: list,
        builder: (context, _) => RefreshIndicator(
          onRefresh: list.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (_actionError != null) ...[AppAlert(message: _actionError!), const SizedBox(height: 12)],
              _body(context, list),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, PagedList<SavedCalculation> list) {
    if (list.isFirstLoad) {
      return const Surface(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [Skeleton(height: 56), SizedBox(height: 12), Skeleton(height: 56), SizedBox(height: 12), Skeleton(height: 56)],
        ),
      );
    }
    if (list.error != null && list.items.isEmpty) {
      return AppAlert(
        message: errorText(list.error!, 'Não foi possível carregar o histórico.'),
        actionLabel: 'Tentar de novo',
        onAction: list.refresh,
      );
    }
    if (list.items.isEmpty) {
      return const Surface(
        child: EmptyState(
          icon: LucideIcons.calculator,
          title: 'Nenhum cálculo salvo',
          message: 'Na calculadora, depois de calcular, use “Salvar no histórico”: o cálculo fica aqui com o método e o manual usados.',
        ),
      );
    }
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceTitle(
            'Cálculos salvos',
            trailing: Builder(
              builder: (buttonContext) => OutlinedButton.icon(
                onPressed: _exporting ? null : () => _exportCsv(buttonContext),
                icon: _exporting
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(LucideIcons.fileSpreadsheet, size: 16),
                label: const Text('Exportar CSV'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
              ),
            ),
          ),
          RowList(children: [for (final c in list.items) _CalculationRow(calculation: c, onDelete: () => _delete(c))]),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Mostrando ${list.items.length} de ${list.total}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  textAlign: TextAlign.center,
                ),
                if (list.error != null) ...[
                  const SizedBox(height: 8),
                  AppAlert(message: errorText(list.error!, 'Não foi possível carregar mais cálculos.')),
                ],
                if (list.hasMore) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: list.loading ? null : list.loadMore,
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: Text(list.loading ? 'Carregando...' : 'Carregar mais'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _dateTime(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${formatDate(d)}, ${two(d.hour)}:${two(d.minute)}';
}

class _CalculationRow extends StatelessWidget {
  const _CalculationRow({required this.calculation, required this.onDelete});

  final SavedCalculation calculation;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final summary = savedSummary(calculation.method, calculation.result);
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    return Semantics(
      label: '${calculation.methodLabel}, ${summary.value} ${summary.unit}',
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => CalculationPdfPage(calculation: calculation)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusBadge(calculation.methodLabel),
                          if (calculation.automatic) const StatusBadge('Automático, do laudo'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          text: summary.value,
                          style: texts.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                          children: [TextSpan(text: ' ${summary.unit}', style: grey)],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(_dateTime(calculation.createdAt), style: grey),
                      if (calculation.reportOrigin != null) Text('Teores de ${calculation.reportOrigin}', style: grey),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(LucideIcons.fileText, size: 14, color: AppColors.textoSecundario),
                          const SizedBox(width: 4),
                          Text('Ver PDF', style: grey?.copyWith(color: AppColors.marca, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir cálculo de ${calculation.methodLabel}',
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: const Icon(LucideIcons.trash2, size: 20),
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
