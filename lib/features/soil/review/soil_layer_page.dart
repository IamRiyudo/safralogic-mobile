import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alert.dart';
import '../../../core/widgets/list_rows.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/form_parts.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surface.dart';
import '../../common/error_text.dart';
import 'review_field_row.dart';
import 'review_logic.dart';
import 'review_models.dart';
import 'review_repository.dart';
import 'review_sections.dart';

/// Uma camada do laudo por tela (no web é uma linha da tabela ao lado do PDF; no
/// celular cada camada tem a sua tela, com o PDF numa tela à parte). Corrige os
/// teores como o laudo imprime; ao salvar o backend converte, reconfere os
/// índices e a tela mostra a nova conferência, as classes e a adubação.
class SoilLayerPage extends StatefulWidget {
  const SoilLayerPage({
    super.key,
    required this.repository,
    required this.analysisId,
    required this.layer,
    required this.multiSample,
    required this.farmFields,
    required this.onChanged,
    this.onOpenPdf,
  });

  final SoilReviewRepository repository;
  final int analysisId;
  final SoilLayer layer;

  /// Laudo com várias amostras: pede a ligação de cada uma ao talhão dela.
  final bool multiSample;
  final List<LinkableField> farmFields;

  /// Chamado com a camada nova depois de salvar ou ligar, para a lista se atualizar.
  final ValueChanged<SoilLayer> onChanged;
  final VoidCallback? onOpenPdf;

  @override
  State<SoilLayerPage> createState() => _SoilLayerPageState();
}

class _SoilLayerPageState extends State<SoilLayerPage> {
  final _form = GlobalKey<FormState>();
  late SoilLayer _layer = widget.layer;
  final Map<ReviewField, TextEditingController> _controllers = {};
  final Map<ReviewField, Draft> _drafts = {};
  int _revision = 0;
  bool _saving = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _resetDrafts();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Volta todos os campos ao que está gravado na camada.
  void _resetDrafts() {
    for (final view in fieldViews(_layer)) {
      final draft = view.initialDraft;
      _drafts[view.field] = draft;
      final controller = _controllers.putIfAbsent(view.field, TextEditingController.new);
      if (controller.text != draft.text) controller.text = draft.text;
    }
  }

  List<ReviewFieldView> get _views => fieldViews(_layer);

  int get _changedCount => _views.where((v) => draftChanged(v, _drafts[v.field]!)).length;

  int get _invalidCount => _views.where((v) => draftError(_drafts[v.field]!.text) != null).length;

  void _setText(ReviewField f, String text) =>
      setState(() {
        _drafts[f] = _drafts[f]!.copyWith(text: text);
        _success = null;
        _error = null;
      });

  void _setUnit(ReviewField f, ReviewUnit unit) =>
      setState(() {
        _drafts[f] = _drafts[f]!.copyWith(unit: unit);
        _success = null;
        _error = null;
      });

  void _restore(ReviewFieldView view) {
    final original = view.original!;
    final text = draftText(original.value);
    _controllers[view.field]!.text = text;
    setState(() => _drafts[view.field] = Draft(text, original.unit));
  }

  void _discard() => setState(() {
        _resetDrafts();
        _error = null;
        _success = null;
        _form.currentState?.reset();
      });

  Future<void> _save() async {
    final changed = _changedCount;
    final body = buildReviewBody(_views, _drafts);
    final formOk = _form.currentState?.validate() ?? true;
    if (!formOk || !body.valid) {
      setState(() {
        _success = null;
        _error = 'Corrija os campos marcados antes de salvar.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });
    try {
      final revised = await widget.repository.review(
        widget.analysisId,
        _layer.id,
        values: body.values,
        units: body.units,
      );
      if (!mounted) return;
      setState(() {
        _layer = revised;
        _saving = false;
        _revision++;
        _resetDrafts();
        _success = changed > 0
            ? 'Correções guardadas no aparelho. A conferência dos índices é refeita quando elas subirem.'
            : 'Leitura confirmada como está.';
      });
      widget.onChanged(revised);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível guardar a correção. Tente de novo.');
      });
    }
  }

  Future<void> _link(int? fieldId, int? depthFrom, int? depthTo) async {
    final linked = await widget.repository.link(
      widget.analysisId,
      _layer.id,
      fieldId: fieldId,
      depthFromCm: depthFrom,
      depthToCm: depthTo,
    );
    if (!mounted) return;
    setState(() {
      _layer = linked;
      // A cultura do talhão ligado muda a classe do K no RS e em SC: reclassifica.
      _revision++;
    });
    widget.onChanged(linked);
  }

  Widget _fieldSection(int number, String title, String description, List<ReviewFieldView> views) {
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormSection(number: number, title: title, description: description),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final v in views) _row(v)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(ReviewFieldView v) => ReviewFieldRow(
        key: ValueKey('row-${v.field.code}-$_revision'),
        view: v,
        controller: _controllers[v.field]!,
        draft: _drafts[v.field]!,
        onText: (t) => _setText(v.field, t),
        onUnit: (u) => _setUnit(v.field, u),
        onRestore: () => _restore(v),
      );

  List<Widget> _sections() {
    final views = _views;
    // Teor que o laudo não trouxe fica recolhido: a lista mostra o que há para conferir.
    bool present(ReviewFieldView v) => v.current.value != null || v.original != null;
    final exchange = [for (final v in views) if (present(v) && v.field.group == ReviewGroup.exchange) v];
    final others = [for (final v in views) if (present(v) && v.field.group == ReviewGroup.others) v];
    final absent = [for (final v in views) if (!present(v)) v];
    var n = widget.multiSample ? 1 : 0;
    final stale = _changedCount > 0;
    final showFertilization = _layer.depthFromCm == null || _layer.depthFromCm! < 20;
    return [
      if (widget.multiSample)
        SampleLinkSurface(
          key: ValueKey('link-${_layer.id}'),
          layer: _layer,
          fields: widget.farmFields,
          onLink: _link,
        ),
      if (exchange.isNotEmpty)
        _fieldSection(++n, 'Complexo de troca', 'Ca, Mg, K, Na, Al e H+Al, como o laudo imprime.', exchange),
      if (others.isNotEmpty)
        _fieldSection(++n, 'Demais teores', 'pH, SMP, argila, matéria orgânica e fósforo.', others),
      if (absent.isNotEmpty)
        Surface(
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('absent-fields'),
              maintainState: true,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              title: Text(
                '${absent.length} ${absent.length == 1 ? 'teor' : 'teores'} que a leitura não trouxe',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(
                [for (final v in absent) v.field.symbol].join(', '),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
              ),
              children: [for (final v in absent) _row(v)],
            ),
          ),
        ),
      OtherResultsBlock(layer: _layer),
      IndexChecksSurface(layer: _layer, stale: stale),
      LayerClassesSurface(
        repository: widget.repository,
        analysisId: widget.analysisId,
        layerId: _layer.id,
        revision: _revision,
        stale: stale,
      ),
      if (showFertilization)
        FertilizationSurface(
          key: ValueKey('fert-${_layer.id}'),
          repository: widget.repository,
          analysisId: widget.analysisId,
          layerId: _layer.id,
        ),
    ];
  }

  Widget _header() {
    final origin = layerOrigin(_layer);
    final situation = layerSituation(_layer);
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(title: layerTitle(_layer)),
          if (origin != null) ...[
            const SizedBox(height: 8),
            DetailLine(label: 'No PDF', value: origin),
          ],
          const SizedBox(height: 12),
          StatusBadge(
            situation.label,
            tone: switch (situation) {
              LayerSituation.attention => BadgeTone.warning,
              LayerSituation.matches => BadgeTone.success,
              LayerSituation.unchecked => BadgeTone.neutral,
            },
            icon: switch (situation) {
              LayerSituation.attention => LucideIcons.triangleAlert,
              LayerSituation.matches => LucideIcons.circleCheck,
              LayerSituation.unchecked => LucideIcons.circleDashed,
            },
          ),
          if (widget.onOpenPdf != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('open-pdf'),
              onPressed: widget.onOpenPdf,
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: const Icon(LucideIcons.fileText, size: 16),
              label: const Text('Ver no PDF'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final texts = Theme.of(context).textTheme;
    final changed = _changedCount;
    final invalid = _invalidCount;
    final summary = invalid > 0
        ? 'Faltam corrigir $invalid ${invalid == 1 ? 'item' : 'itens'}.'
        : changed > 0
            ? '$changed ${changed == 1 ? 'teor alterado' : 'teores alterados'} nesta camada.'
            : 'Bate com o PDF? Confirme a leitura.';
    return Material(
      color: AppColors.cartao,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[AppAlert(message: _error!), const SizedBox(height: 8)],
              if (_success != null) ...[AppAlert(kind: AlertKind.success, message: _success!), const SizedBox(height: 8)],
              if (_error == null && _success == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(summary, key: const Key('review-summary'), style: texts.bodyMedium),
                ),
              Row(
                children: [
                  if (changed > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('review-discard'),
                        onPressed: _saving ? null : _discard,
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                        child: const Text('Descartar'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton(
                      key: const Key('review-save'),
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                      child: Text(_saving ? 'Salvando...' : (changed > 0 ? 'Salvar correções' : 'Confirmar leitura')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections();
    return PopScope(
      canPop: _changedCount == 0,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final discard = await showConfirmDialog(
          context,
          title: 'Descartar as alterações?',
          message: 'Os teores que você mudou nesta camada ainda não foram salvos.',
          confirmLabel: 'Descartar e sair',
          destructive: true,
        );
        if (discard) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Revisar leitura')),
        bottomNavigationBar: _bottomBar(),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            // Formulário longo em SingleChildScrollView: num ListView, o campo
            // abaixo da dobra não existe na árvore e o validate() não o alcança.
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    for (final s in sections) ...[const SizedBox(height: 16), s],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
