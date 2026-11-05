import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alert.dart';
import '../../../core/widgets/form_parts.dart';
import '../../../core/widgets/surface.dart';
import '../soil_models.dart';
import 'review_field_row.dart';
import 'review_logic.dart';
import 'review_models.dart';
import 'review_repository.dart';

/// Os teores de uma camada do laudo como a calculadora os digita. O backend
/// já entrega cátions em cmolc/dm³ e a argila em %, então nada se converte aqui.
/// Todos os campos do laudo são reescritos, inclusive os ausentes (em branco):
/// trocar de laudo não pode deixar o alumínio do anterior junto do cálcio do novo.
Map<String, String> calculatorValuesFromLayer(SoilLayer layer) {
  String text(ReviewField f) => draftText(layer.values[f]);
  return {
    'unit': 'CMOLC_DM3',
    'calcium': text(ReviewField.calcium),
    'magnesium': text(ReviewField.magnesium),
    'potassium': text(ReviewField.potassium),
    'sodium': text(ReviewField.sodium),
    'aluminum': text(ReviewField.aluminum),
    'potentialAcidity': text(ReviewField.potentialAcidity),
    'smpIndex': text(ReviewField.smpIndex),
    'clayContent': text(ReviewField.clay),
    'clayUnit': 'PERCENT',
    // A calagem de MG usa a argila da mesma camada dos teores (0–20 cm em geral).
    'limingClayContent': text(ReviewField.clay),
    'limingClayUnit': 'PERCENT',
  };
}

/// Aviso único antes de usar a camada: valor impossível primeiro (costuma
/// explicar a divergência) e depois os índices que não batem.
List<String> layerWarnings(SoilLayer layer) {
  final out = <String>[
    for (final o in layer.outOfRange) describeOutOfRange(o),
  ];
  for (final c in layer.indexChecks ?? const <IndexCheck>[]) {
    if (c.status != CheckStatus.divergent) continue;
    final info = indexInfo[c.index];
    if (info == null || c.calculated == null || c.declared == null) continue;
    out.add(
      'O índice ${info.label} recalculado é ${formatReviewNumber(c.calculated!, maxDecimals: 2)}${info.unit}, '
      'e o laudo imprime ${formatReviewNumber(c.declared!, maxDecimals: 2)}${info.unit}. ${info.recheck}',
    );
  }
  return out;
}

/// Preenche a amostra a partir de um laudo já lido (`SeletorAnaliseExtraida` do
/// web). Só aparece quando existe laudo lido; sem isso a calculadora segue como era.
class CalculatorLayerPicker extends StatefulWidget {
  const CalculatorLayerPicker({
    super.key,
    required this.fieldId,
    required this.analyses,
    required this.review,
    required this.onPicked,
    this.onCleared,
  });

  final int fieldId;
  /// Laudos já lidos do talhão (revisado também serve: é a leitura conferida).
  final List<SoilAnalysis> analyses;
  final SoilReviewRepository review;

  /// A camada escolhida: a calculadora preenche os campos e guarda o id da camada.
  final void Function(SoilLayer layer) onPicked;

  /// Voltou a digitar à mão: a calculadora deixa de registrar a origem do laudo.
  final VoidCallback? onCleared;

  @override
  State<CalculatorLayerPicker> createState() => _CalculatorLayerPickerState();
}

class _CalculatorLayerPickerState extends State<CalculatorLayerPicker> {
  List<SoilLayer> _layers = const [];
  SoilAnalysis? _analysis;
  SoilLayer? _picked;
  bool _noSampleForField = false;
  bool _loadingLayers = false;
  String? _error;

  Future<void> _chooseAnalysis(SoilAnalysis? analysis) async {
    setState(() {
      _analysis = analysis;
      _layers = const [];
      _picked = null;
      _noSampleForField = false;
      _error = null;
      _loadingLayers = analysis != null;
    });
    if (analysis == null) {
      widget.onCleared?.call();
      return;
    }
    try {
      final all = await widget.review.layers(analysis.id);
      if (!mounted) return;
      // No laudo de várias amostras, só as ligadas a este talhão são dele.
      final multi = isMultiSample(all);
      final mine = multi ? [for (final c in all) if (c.fieldId == widget.fieldId) c] : all;
      setState(() {
        _layers = mine;
        _noSampleForField = multi && mine.isEmpty;
        _loadingLayers = false;
      });
      // Uma camada só: não faz sentido pedir para escolher.
      if (mine.length == 1) _pick(mine.first);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _loadingLayers = false;
        _error = 'Não foi possível ler as camadas desse laudo. Digite os teores à mão.';
      });
    }
  }

  void _pick(SoilLayer layer) {
    setState(() => _picked = layer);
    widget.onPicked(layer);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.analyses.isEmpty) return const SizedBox.shrink();
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final analysis = _analysis;
    final picked = _picked;
    final warnings = picked == null ? const <String>[] : layerWarnings(picked);
    final selector = _layers.any((c) => c.depthFromCm != null && !c.depthFromLink) ? 'Profundidade' : 'Amostra';
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Preencher a partir de um laudo'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Laudo'),
                FieldBox(
                  key: const Key('layer-picker-analysis'),
                  text: analysis?.fileName ?? 'Digitar os teores manualmente',
                  placeholder: analysis == null,
                  icon: LucideIcons.chevronsUpDown,
                  onTap: () async {
                    final picked = await showChoiceSheet<int>(
                      context,
                      title: 'Laudo',
                      options: [
                        (-1, 'Digitar os teores manualmente'),
                        for (final a in widget.analyses) (a.id, a.labName == null ? a.fileName : '${a.fileName}, ${a.labName}'),
                      ],
                      current: analysis?.id ?? -1,
                    );
                    if (picked == null) return;
                    await _chooseAnalysis(picked == -1 ? null : widget.analyses.firstWhere((a) => a.id == picked));
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Os teores vêm do laudo já convertidos para cmolc/dm³. Confira antes de calcular: você pode corrigir qualquer campo.',
                  style: grey,
                ),
                if (_loadingLayers) ...[const SizedBox(height: 12), const Skeleton(height: 44, radius: 10)],
                if (_error != null) ...[const SizedBox(height: 12), AppAlert(message: _error!)],
                if (_layers.length > 1) ...[
                  const SizedBox(height: 16),
                  FieldLabel(selector),
                  FieldBox(
                    key: const Key('layer-picker-layer'),
                    text: picked == null ? 'Escolha ${selector == 'Amostra' ? 'a amostra' : 'a profundidade'}' : layerLabel(picked),
                    placeholder: picked == null,
                    icon: LucideIcons.chevronsUpDown,
                    onTap: () async {
                      final id = await showChoiceSheet<int>(
                        context,
                        title: selector,
                        options: [for (final c in _layers) (c.id, layerLabel(c))],
                        current: picked?.id,
                      );
                      if (id != null) _pick(_layers.firstWhere((c) => c.id == id));
                    },
                  ),
                ],
                if (_noSampleForField) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Este laudo tem várias amostras e nenhuma está ligada a este talhão. Ligue cada amostra ao talhão dela na revisão do laudo.',
                    style: grey,
                  ),
                ],
                if (picked != null && analysis != null) ...[
                  const SizedBox(height: 12),
                  AppAlert(
                    kind: AlertKind.success,
                    message: 'Campos preenchidos a partir de ${analysis.fileName}, ${layerLabel(picked)}.',
                  ),
                ],
                for (final w in warnings) ...[const SizedBox(height: 12), AppAlert(kind: AlertKind.warning, message: w)],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
