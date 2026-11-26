import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app_scope.dart';
import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alert.dart';
import '../../../core/widgets/list_rows.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surface.dart';
import '../../common/error_text.dart';
import '../../pdf/pdf_viewer_page.dart';
import 'review_logic.dart';
import 'review_models.dart';
import 'review_repository.dart';
import 'review_sections.dart';
import 'soil_layer_page.dart';

/// Revisão da leitura do laudo (`RevisarLaudoPage` do web): a IA leu os teores do
/// PDF e o agrônomo confere cada camada contra ele, corrige o que estiver errado
/// e vê a interpretação e a adubação. No celular a lista de camadas leva a uma
/// tela por camada, e o PDF abre em tela cheia à parte.
class SoilReviewPage extends StatefulWidget {
  const SoilReviewPage({
    super.key,
    required this.analysisId,
    required this.fileName,
    required this.loadPdf,
    this.repository,
    this.farmFields,
    this.pdfViewerBuilder = defaultPdfBytesViewer,
  });

  final int analysisId;
  final String fileName;

  /// Os bytes do PDF do laudo: o guardado no aparelho ou, com sinal, o baixado.
  final Future<Uint8List> Function() loadPdf;

  /// Troca nos testes; por padrão usa a API do app.
  final SoilReviewRepository? repository;

  /// Talhões da fazenda do laudo, para ligar as amostras. Sem valor, vêm da agenda.
  final List<LinkableField>? farmFields;
  final PdfBytesViewer pdfViewerBuilder;

  @override
  State<SoilReviewPage> createState() => _SoilReviewPageState();
}

class _SoilReviewPageState extends State<SoilReviewPage> {
  SoilReviewRepository? _repo;
  ReviewedAnalysis? _analysis;
  List<SoilLayer>? _layers;
  Object? _error;
  bool _loading = true;
  bool _started = false;

  SoilReviewRepository get _repository => _repo ??= widget.repository ?? SoilReviewRepository.of(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final analysis = await _repository.analysis(widget.analysisId);
      // Só laudo já lido tem camadas; antes disso a lista fica vazia, com o motivo.
      final readable = analysis.status == 'EXTRACTED' || analysis.status == 'REVIEWED';
      final layers = readable ? await _repository.layers(widget.analysisId) : <SoilLayer>[];
      if (!mounted) return;
      setState(() {
        _analysis = analysis;
        _layers = layers;
        _loading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Salvar uma camada marca o laudo como revisado: relê só o laudo.
  Future<void> _refreshAnalysis() async {
    try {
      final analysis = await _repository.analysis(widget.analysisId);
      if (mounted) setState(() => _analysis = analysis);
    } on Exception {
      // A lista de camadas segue válida; a data da revisão se atualiza na próxima abertura.
    }
  }

  void _openPdf() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PdfViewerPage(
          title: widget.fileName,
          fileName: widget.fileName,
          load: widget.loadPdf,
          viewerBuilder: widget.pdfViewerBuilder,
        ),
      ),
    );
  }

  List<LinkableField> _farmFields() {
    final given = widget.farmFields;
    if (given != null) return given;
    final agenda = AppScope.of(context).agenda;
    final field = _analysis == null ? null : agenda.field(_analysis!.fieldId);
    if (field == null) return const [];
    return [
      for (final f in agenda.snapshot?.fields ?? const []) if (f.farmId == field.farmId) (id: f.id, name: f.identification),
    ];
  }

  String? _rowSubtitle(SoilLayer c, bool multi) {
    final text = [layerOrigin(c), if (multi && c.fieldId == null) 'sem talhão ligado'].whereType<String>().join(', ');
    return text.isEmpty ? null : text;
  }

  void _openLayer(SoilLayer layer) {
    final layers = _layers!;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SoilLayerPage(
          repository: _repository,
          analysisId: widget.analysisId,
          layer: layer,
          multiSample: isMultiSample(layers),
          farmFields: isMultiSample(layers) ? _farmFields() : const [],
          onOpenPdf: _openPdf,
          onChanged: (revised) {
            if (!mounted) return;
            setState(() => _layers = [for (final c in _layers!) c.id == revised.id ? revised : c]);
            _refreshAnalysis();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar leitura do laudo')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: _children(context),
          ),
        ),
      ),
    );
  }

  List<Widget> _children(BuildContext context) {
    if (_loading) {
      return const [
        Surface(
          padding: EdgeInsets.all(16),
          child: Column(children: [Skeleton(height: 24, width: 200), SizedBox(height: 12), Skeleton(height: 56), SizedBox(height: 8), Skeleton(height: 56)]),
        ),
      ];
    }
    if (_error != null) {
      return [
        AppAlert(
          message: errorText(_error!, 'Não deu para abrir o laudo.'),
          actionLabel: 'Tentar de novo',
          onAction: _load,
        ),
      ];
    }
    final analysis = _analysis!;
    final layers = _layers!;
    final reviewed = analysis.reviewedAt;
    final header = Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: PageHeader(title: analysis.fileName),
          ),
          if ((analysis.labName ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            DetailLine(label: 'Laboratório', value: analysis.labName),
          ],
          const SizedBox(height: 12),
          StatusBadge(
            reviewed == null ? 'Lido pela IA, ainda não revisado' : 'Revisado em ${formatDate(reviewed)}',
            tone: reviewed == null ? BadgeTone.warning : BadgeTone.success,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('review-open-pdf'),
            onPressed: _openPdf,
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(LucideIcons.fileText, size: 16),
            label: const Text('Ver o PDF'),
          ),
        ],
      ),
    );
    if (layers.isEmpty) {
      final waiting = analysis.id < 0;
      final reading = analysis.status == 'PENDING';
      return [
        header,
        const SizedBox(height: 16),
        Surface(
          child: EmptyState(
            icon: reading || waiting ? LucideIcons.hourglass : LucideIcons.fileX,
            title: waiting
                ? 'Este laudo ainda não foi enviado'
                : reading
                ? 'A IA ainda está lendo este laudo'
                : 'Não há teores lidos para revisar',
            message: waiting
                ? 'A leitura por IA só acontece depois de enviar. Com sinal, o laudo sobe sozinho; depois a leitura aparece aqui.'
                : reading
                ? 'A leitura leva alguns instantes. Volte daqui a pouco para conferir.'
                : 'A leitura automática não conseguiu extrair os teores deste PDF. Você ainda pode digitá-los na calculadora.',
            action: reading || waiting
                ? OutlinedButton(
                    onPressed: _load,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: const Text('Atualizar'),
                  )
                : null,
          ),
        ),
      ];
    }
    final multi = isMultiSample(layers);
    final selector = layers.any((c) => c.depthFromCm != null && !c.depthFromLink) ? 'Profundidades' : 'Amostras';
    return [
      header,
      const SizedBox(height: 16),
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SurfaceTitle(selector),
            RowList(
              children: [
                for (final c in layers)
                  ListRow(
                    key: Key('layer-${c.id}'),
                    title: layerLabel(c),
                    subtitle: _rowSubtitle(c, multi),
                    leading: Icon(
                      switch (layerSituation(c)) {
                        LayerSituation.attention => LucideIcons.triangleAlert,
                        LayerSituation.matches => LucideIcons.circleCheck,
                        LayerSituation.unchecked => LucideIcons.circleDashed,
                      },
                      size: 16,
                      color: switch (layerSituation(c)) {
                        LayerSituation.attention => AppColors.alertaForte,
                        LayerSituation.matches => AppColors.sucessoForte,
                        LayerSituation.unchecked => AppColors.textoSecundario,
                      },
                    ),
                    meta: Align(
                      alignment: Alignment.centerLeft,
                      child: StatusBadge(
                        layerSituation(c).label,
                        tone: switch (layerSituation(c)) {
                          LayerSituation.attention => BadgeTone.warning,
                          LayerSituation.matches => BadgeTone.success,
                          LayerSituation.unchecked => BadgeTone.neutral,
                        },
                      ),
                    ),
                    onTap: () => _openLayer(c),
                  ),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}
