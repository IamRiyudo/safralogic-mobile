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
import '../common/paged_footer.dart';
import '../pdf/pdf_viewer_page.dart';
import 'pick_pdf.dart';
import 'review/review_repository.dart';
import 'review/soil_review_page.dart';
import 'soil_diagnosis_page.dart';
import 'soil_models.dart';
import 'soil_repository.dart';

/// Aba Laudos da ficha do talhão (`PainelAnaliseSolo` do web): enviar o PDF do
/// laboratório, ver o PDF, gerar o diagnóstico e excluir. Lê do aparelho e
/// funciona sem sinal; a leitura por IA só acontece depois que o laudo sobe.
///
/// O backend só aceita PDF (até 15 MB); foto do laudo não passa, então não há
/// "fotografar" aqui.
class SoilTab extends StatefulWidget {
  const SoilTab({
    super.key,
    required this.fieldId,
    this.repository,
    this.pickPdf = pickPdfFromDevice,
    this.pdfViewerBuilder = defaultPdfBytesViewer,
    this.onOpenCalculator,
    this.reviewRepository,
  });

  final int fieldId;

  /// Troca nos testes; por padrão usa a API do app.
  final SoilRepository? repository;
  final PickPdf pickPdf;
  final PdfBytesViewer pdfViewerBuilder;

  /// Ponto de entrada da calculadora do talhão. Sem valor, o botão não aparece.
  final VoidCallback? onOpenCalculator;

  /// Troca nos testes a API da revisão do laudo.
  final SoilReviewRepository? reviewRepository;

  @override
  State<SoilTab> createState() => _SoilTabState();
}

class _SoilTabState extends State<SoilTab> {
  SoilRepository? _repo;
  PagedList<SoilAnalysis>? _list;
  bool _busy = false;
  String? _error;

  StreamSubscription<void>? _changes;
  Timer? _debounce;

  SoilRepository get _repository => _repo ??= widget.repository ?? SoilRepository.of(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    _list = PagedList<SoilAnalysis>((page) => _repository.page(widget.fieldId, page))..refresh();
    // Laudo que sobe, é lido ou revisado muda no aparelho: a lista relê sozinha.
    _changes = _repository.changes.listen((_) {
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

  Future<void> _upload() async {
    final PickedPdf? picked;
    try {
      picked = await widget.pickPdf();
    } on Exception {
      setState(() => _error = 'Não foi possível abrir o seletor de arquivos.');
      return;
    }
    if (picked == null || !mounted) return;

    final problem = SoilRepository.validate(picked.name, picked.bytes);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final toast = AppToast.of(context);
    try {
      await _repository.upload(widget.fieldId, picked.bytes, picked.name);
      if (!mounted) return;
      setState(() => _busy = false);
      toast.show('Laudo guardado no aparelho', description: '${picked.name}. Sobe sozinho com sinal; a leitura só começa depois.');
      await _list!.refresh();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e, 'Não foi possível guardar o laudo. Confira se é um PDF válido.');
      });
    }
  }

  Future<void> _delete(SoilAnalysis a) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Excluir laudo',
      message: 'Excluir ${a.fileName} apaga o PDF e a leitura dele. Não dá para desfazer.',
      confirmLabel: 'Excluir laudo',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final toast = AppToast.of(context);
    try {
      await _repository.delete(a);
      if (!mounted) return;
      setState(() => _busy = false);
      toast.show('Laudo excluído', description: a.fileName);
      await _list!.refresh();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e, 'Não foi possível excluir o laudo.');
      });
    }
  }

  void _openPdf(SoilAnalysis a) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PdfViewerPage(
          title: a.fileName,
          fileName: a.fileName,
          load: () => _repository.pdf(a),
          viewerBuilder: widget.pdfViewerBuilder,
        ),
      ),
    );
  }

  void _review(SoilAnalysis a) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SoilReviewPage(
          analysisId: a.id,
          fileName: a.fileName,
          repository: widget.reviewRepository,
          loadPdf: () => _repository.pdf(a),
          pdfViewerBuilder: widget.pdfViewerBuilder,
        ),
      ),
    ).then((_) => _list?.refresh());
  }

  void _diagnose(SoilAnalysis a) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SoilDiagnosisPage(analysis: a, repository: _repository)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list!;
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    AppAlert(message: _error!),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    onPressed: _busy ? null : _upload,
                    icon: const Icon(LucideIcons.upload, size: 16),
                    label: Text(_busy ? 'Aguarde…' : 'Enviar laudo'),
                  ),
                  if (widget.onOpenCalculator != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: widget.onOpenCalculator,
                      icon: const Icon(LucideIcons.calculator, size: 16),
                      label: const Text('Calculadora do talhão'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'O PDF que o laboratório enviou, com até 15 MB.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                  const SizedBox(height: 4),
                  // Aviso da LGPD (art. 9º, V, e art. 33): a leitura sai do Brasil.
                  Text(
                    'A IA da Anthropic, nos Estados Unidos, lê o laudo e apaga o arquivo em até 30 dias. '
                    'No laudo digital, nome, documento, e-mail e telefone são cobertos antes do envio.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
              ),
            ),
            const Divider(),
            ..._body(context, list),
          ],
        );
      },
    );
  }

  List<Widget> _body(BuildContext context, PagedList<SoilAnalysis> list) {
    if (list.isFirstLoad) {
      return const [
        Padding(
          padding: EdgeInsets.all(16),
          child: Column(children: [Skeleton(height: 56), SizedBox(height: 12), Skeleton(height: 56)]),
        ),
      ];
    }
    if (list.error != null && list.items.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(16),
          child: AppAlert(
            message: errorText(list.error!, 'Não deu para carregar os laudos.'),
            actionLabel: 'Tentar de novo',
            onAction: list.refresh,
          ),
        ),
      ];
    }
    if (list.items.isEmpty) {
      return const [
        EmptyState(
          icon: LucideIcons.fileText,
          title: 'Nenhum laudo enviado',
          message: 'Envie o PDF que o laboratório mandou: a leitura dele preenche a calculadora.',
        ),
      ];
    }
    return [
      RowList(children: [for (final a in list.items) _row(context, a)]),
      if (list.total > 20 || list.error != null || list.hasMore) ...[
        const Divider(),
        PagedFooter<SoilAnalysis>(list: list, noun: 'laudos'),
      ],
    ];
  }

  Widget _row(BuildContext context, SoilAnalysis a) {
    final state = a.state;
    final grey = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario);
    return ListRow(
      title: a.fileName,
      subtitle: 'Enviado em ${formatDate(a.createdAt)}${a.labName == null ? '' : ', ${a.labName}'}',
      leading: const Icon(LucideIcons.fileText, size: 16, color: AppColors.textoSecundario),
      onTap: () => _openPdf(a),
      meta: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(
              a.waitingUpload
                  ? 'Aguardando envio'
                  : state == null
                  ? 'Leitura não informada'
                  : 'Leitura: ${state.label.toLowerCase()}',
              tone: a.waitingUpload ? BadgeTone.warning : switch (state) {
                ExtractionState.reviewed => BadgeTone.success,
                ExtractionState.extracted => BadgeTone.warning,
                ExtractionState.failed => BadgeTone.danger,
                _ => BadgeTone.neutral,
              },
            ),
          ),
          if (a.waitingUpload) ...[
            const SizedBox(height: 4),
            Text('A leitura por IA só começa depois de enviar. O PDF fica guardado neste aparelho e sobe com sinal.', style: grey),
          ],
          if (state == ExtractionState.failed) ...[
            const SizedBox(height: 4),
            Text('A leitura automática falhou. O PDF continua disponível.', style: grey),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (state?.canDiagnose ?? false)
                OutlinedButton.icon(
                  key: Key('review-${a.id}'),
                  onPressed: _busy ? null : () => _review(a),
                  icon: const Icon(LucideIcons.listChecks, size: 16),
                  label: const Text('Revisar leitura'),
                ),
              if (state?.canDiagnose ?? false)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _diagnose(a),
                  icon: const Icon(LucideIcons.stethoscope, size: 16),
                  label: const Text('Gerar diagnóstico'),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _delete(a),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.erroForte,
                  side: const BorderSide(color: AppColors.erro),
                ),
                icon: const Icon(LucideIcons.trash2, size: 16),
                label: const Text('Excluir'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
