import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/format.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../common/paged_footer.dart';
import 'generate_report_page.dart';
import 'report_models.dart';
import 'report_pdf_page.dart';
import 'report_sharing.dart';
import 'reports_repository.dart';
import 'send_report_page.dart';

/// Documentação e relatórios (`RelatoriosPage` do web): histórico paginado,
/// do mais recente ao mais antigo, com gerar, ver o PDF e enviar ao produtor.
/// A lista vem do aparelho: o pedido sem sinal aparece como "Na fila" e o PDF
/// já baixado abre sem sinal. O servidor monta o PDF em segundo plano; enquanto
/// houver relatório "Gerando", a tela baixa só os relatórios a cada 5 s e avisa
/// quando um fica pronto ou falha.
/// Ligue na aba "Mais" com `Navigator.push(MaterialPageRoute(builder: (_) => const ReportsPage()))`.
class ReportsPage extends StatefulWidget {
  const ReportsPage({
    super.key,
    this.repository,
    this.viewerBuilder = defaultPdfViewer,
    this.share = shareReportPdf,
    this.follow,
  });

  /// Troca nos testes; em produção sai do `AppScope`.
  final ReportsRepository? repository;
  final PdfViewerBuilder viewerBuilder;
  final ShareReportPdf share;

  /// Troca nos testes; em produção baixa os relatórios pela sincronização.
  final Future<void> Function()? follow;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late final ReportsRepository _repo;
  late final PagedList<Report> _list;
  bool _ready = false;

  /// Nome da safra por id, carregado sob demanda por talhão.
  final Map<int, String> _cycleNames = {};
  final Set<int> _cycleFieldsAsked = {};
  StreamSubscription<void>? _changes;
  SyncCoordinator? _coordinator;

  /// Ritmo do acompanhamento: o PDF sem IA sai em segundos; com IA, em minutos.
  static const _followEvery = Duration(seconds: 5);
  Timer? _following;
  Set<int> _generating = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final scope = AppScope.of(context);
    _repo = widget.repository ?? ReportsRepository.of(scope);
    _coordinator = scope.coordinator;
    _list = PagedList(_repo.listPage)
      ..addListener(_askCycleNames)
      ..addListener(_trackGeneration);
    _list.refresh();
    // Relatório que acabou de subir, ou que desceu do servidor, relê a lista.
    _changes = scope.local.changes.listen((_) => _list.refresh());
  }

  @override
  void dispose() {
    _following?.cancel();
    _changes?.cancel();
    _list.dispose();
    super.dispose();
  }

  void _askCycleNames() {
    for (final report in _list.items) {
      if (report.cycleId == null || !_cycleFieldsAsked.add(report.fieldId)) continue;
      _repo.cyclesOf(report.fieldId).then((cycles) {
        if (!mounted) return;
        setState(() {
          for (final c in cycles) {
            _cycleNames[c.id] = c.name;
          }
        });
      });
    }
  }

  /// Avisa o que terminou desde a última leitura e acompanha só enquanto houver
  /// relatório em geração: com a lista parada, nada de consulta ao servidor.
  void _trackGeneration() {
    if (_list.isFirstLoad) return;
    for (final r in _list.items) {
      if (!_generating.contains(r.id)) continue;
      if (r.ready) {
        showToast(context, 'Relatório pronto', description: '${r.type.label}. Toque nele para ver o PDF.');
      } else if (r.failed) {
        showToast(
          context,
          'Relatório não gerado',
          kind: ToastKind.error,
          description: r.failure?.text ?? r.type.label,
        );
      }
    }
    _generating = {for (final r in _list.items) if (r.generating) r.id};
    if (_generating.isEmpty) {
      _following?.cancel();
      _following = null;
    } else {
      _following ??= Timer.periodic(_followEvery, (_) => _follow());
    }
  }

  Future<void> _follow() => widget.follow?.call() ?? _coordinator?.refresh('reports') ?? Future.value();

  Future<void> _requestAgain(Report failed) async {
    final toast = AppToast.of(context);
    try {
      final report = await _repo.requestAgain(failed, clientRequestId: newUuid());
      toast.show('Pedido de relatório guardado', description: '${report.type.label}. O PDF é gerado no servidor quando houver sinal.');
    } on Exception catch (e) {
      toast.show(errorText(e, 'Não deu para pedir o relatório de novo.'), kind: ToastKind.error);
    }
  }

  String _fieldName(int id) =>
      AppScope.of(context).agenda.field(id)?.identification ?? 'Talhão removido';

  String? _farmName(int id) => AppScope.of(context).agenda.farm(id)?.name;

  Future<void> _generate() async {
    final report = await Navigator.of(context).push<Report>(
      MaterialPageRoute(builder: (_) => GenerateReportPage(repository: _repo)),
    );
    if (report == null || !mounted) return;
    showToast(
      context,
      'Pedido de relatório guardado',
      description: '${report.type.label}. O PDF é gerado no servidor quando houver sinal.',
    );
  }

  Future<void> _open(Report report) async {
    final action = await showModalBottomSheet<_Action>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
      ),
      builder: (_) => _ActionsSheet(report: report),
    );
    if (action == null || !mounted) return;
    if (action == _Action.again) return _requestAgain(report);
    final route = switch (action) {
      _Action.again => null,
      _Action.view => MaterialPageRoute<void>(
          builder: (_) => ReportPdfPage(
            report: report,
            repository: _repo,
            viewerBuilder: widget.viewerBuilder,
            share: widget.share,
          ),
        ),
      _Action.send => MaterialPageRoute<void>(
          builder: (_) => SendReportPage(
            report: report,
            repository: _repo,
            fieldName: _fieldName(report.fieldId),
            share: widget.share,
          ),
        ),
    };
    if (route != null) await Navigator.of(context).push(route);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios')),
      body: ListenableBuilder(
        listenable: _list,
        builder: (context, _) => RefreshIndicator(
          onRefresh: _list.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              PageHeader(
                title: 'Documentação e relatórios',
                subtitle: _list.isFirstLoad || _list.error != null && _list.items.isEmpty
                    ? null
                    : _list.total == 0
                        ? 'Nenhum relatório gerado ainda'
                        : _list.total == 1
                            ? '1 relatório gerado'
                            : '${_list.total} relatórios gerados',
              ),
              const SizedBox(height: 16),
              Surface(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: _generate,
                  icon: const Icon(LucideIcons.filePlus, size: 18),
                  label: const Text('Gerar relatório'),
                ),
              ),
              const SizedBox(height: 16),
              _content(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    if (_list.isFirstLoad) {
      return const Surface(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(height: 18, width: 220),
            SizedBox(height: 8),
            Skeleton(height: 14),
            SizedBox(height: 24),
            Skeleton(height: 18, width: 180),
            SizedBox(height: 8),
            Skeleton(height: 14),
          ],
        ),
      );
    }
    if (_list.items.isEmpty && _list.error != null) {
      return Surface(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: errorText(_list.error!, 'Não deu para carregar os relatórios.'),
          actionLabel: 'Tentar de novo',
          onAction: _list.refresh,
        ),
      );
    }
    if (_list.items.isEmpty) {
      return Surface(
        child: EmptyState(
          icon: LucideIcons.fileText,
          title: 'Nenhum relatório gerado ainda',
          message: 'O relatório junta as visitas, as operações e as análises de um talhão num PDF para o produtor.',
          action: FilledButton(onPressed: _generate, child: const Text('Gerar o primeiro')),
        ),
      );
    }
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowList(children: [for (final r in _list.items) _row(r)]),
          const Divider(),
          PagedFooter<Report>(list: _list, noun: 'relatórios'),
        ],
      ),
    );
  }

  Widget _row(Report r) {
    final farm = _farmName(r.farmId);
    final safra = r.cycleId == null ? null : _cycleNames[r.cycleId];
    final d = r.createdAt.toLocal();
    final hour = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return ListRow(
      title: r.type.label,
      subtitle: '${_fieldName(r.fieldId)}${farm == null ? '' : ', $farm'}\n'
          '${formatDate(d)}, $hour${r.generatedByName == null ? '' : ', ${r.generatedByName}'}',
      meta: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _statusBadge(r),
              if (safra != null) StatusBadge(safra),
              if (r.useAi) const StatusBadge('Com síntese da IA', icon: LucideIcons.sparkles),
            ],
          ),
          if (r.failed && r.failure != null) ...[
            const SizedBox(height: 4),
            Text(
              r.failure!.text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
            ),
          ],
        ],
      ),
      leading: const Icon(LucideIcons.fileText, size: 16, color: AppColors.textoSecundario),
      // Só o pronto tem PDF; da falha que repetir resolve, sai o "Pedir de novo".
      onTap: r.ready || r.canRetry ? () => _open(r) : null,
    );
  }
}

/// Situação sempre escrita, com a cor de apoio do web.
Widget _statusBadge(Report r) {
  if (r.pending) return const StatusBadge('Na fila', icon: LucideIcons.clock);
  return switch (r.status) {
    ReportStatus.generating =>
      StatusBadge(r.status.label, tone: BadgeTone.warning, icon: LucideIcons.loaderCircle),
    ReportStatus.ready => StatusBadge(r.status.label, tone: BadgeTone.success),
    ReportStatus.failed => StatusBadge(r.status.label, tone: BadgeTone.danger),
  };
}

enum _Action { view, send, again }

class _ActionsSheet extends StatelessWidget {
  const _ActionsSheet({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceTitle(report.type.label),
          if (report.ready) ...[
            ListRow(
              title: 'Ver PDF',
              leading: const Icon(LucideIcons.eye, size: 16, color: AppColors.textoSecundario),
              onTap: () => Navigator.of(context).pop(_Action.view),
            ),
            const Divider(),
            ListRow(
              title: 'Enviar ao produtor',
              leading: const Icon(LucideIcons.send, size: 16, color: AppColors.textoSecundario),
              onTap: () => Navigator.of(context).pop(_Action.send),
            ),
          ] else
            ListRow(
              title: 'Pedir de novo',
              leading: const Icon(LucideIcons.rotateCcw, size: 16, color: AppColors.textoSecundario),
              onTap: () => Navigator.of(context).pop(_Action.again),
            ),
        ],
      ),
    );
  }
}
