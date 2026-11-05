import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alert.dart';
import '../../../core/widgets/form_parts.dart';
import '../../../core/widgets/list_rows.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surface.dart';
import '../../calculator/calculator_inputs.dart' show parseDecimal;
import '../../common/error_text.dart';
import 'review_field_row.dart';
import 'review_logic.dart';
import 'review_models.dart';
import 'review_repository.dart';

/// Talhão da mesma fazenda do laudo, para ligar uma amostra a ele.
typedef LinkableField = ({int id, String name});

// ---- conferência dos índices ----

/// Os índices que o laboratório imprime contra os que o backend recalcula dos
/// teores gravados. É o oráculo da revisão: quando a correção acerta, a linha confere.
class IndexChecksSurface extends StatelessWidget {
  const IndexChecksSurface({super.key, required this.layer, required this.stale});

  final SoilLayer layer;

  /// Há teor alterado e ainda não salvo: a conferência mostra os valores salvos.
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final checks = layer.indexChecks ?? const <IndexCheck>[];
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Conferência com o que o laudo imprime'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stale) ...[
                  const AppAlert(
                    kind: AlertKind.info,
                    message: 'Mostra os valores salvos. Salve para conferir de novo com o que você alterou.',
                  ),
                  const SizedBox(height: 12),
                ],
                if (checks.isEmpty)
                  Text(
                    'Este laudo não imprime SB, T, V% nem m%, então a leitura não tem como ser conferida por eles. Confira os teores direto no PDF.',
                    style: texts.bodyMedium,
                  )
                else
                  for (var i = 0; i < checks.length; i++) ...[
                    if (i > 0) const Divider(height: 24),
                    _CheckBlock(check: checks[i], grey: grey),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckBlock extends StatelessWidget {
  const _CheckBlock({required this.check, required this.grey});

  final IndexCheck check;
  final TextStyle? grey;

  @override
  Widget build(BuildContext context) {
    final info = indexInfo[check.index];
    final unit = info?.unit ?? '';
    final (label, tone, icon) = switch (check.status) {
      CheckStatus.ok => ('Confere', BadgeTone.success, LucideIcons.circleCheck),
      CheckStatus.divergent => ('Não bate', BadgeTone.warning, LucideIcons.triangleAlert),
      CheckStatus.outOfRange => ('Fora da faixa', BadgeTone.warning, LucideIcons.triangleAlert),
      CheckStatus.notPossible => ('Sem dado para conferir', BadgeTone.neutral, LucideIcons.circleDashed),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(info?.label ?? check.index, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(label, tone: tone, icon: icon),
          ],
        ),
        const SizedBox(height: 4),
        DetailLine(
          label: 'No laudo',
          value: check.declared == null ? 'não imprime' : '${formatReviewNumber(check.declared!, maxDecimals: 2)}$unit',
        ),
        DetailLine(
          label: 'Recalculado',
          value: check.calculated == null ? 'sem dado' : '${formatReviewNumber(check.calculated!, maxDecimals: 2)}$unit',
        ),
        if (check.status == CheckStatus.divergent)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${check.divergencePct == null ? '' : 'Diferença de ${formatReviewNumber(check.divergencePct!, maxDecimals: 2)}%. '}${info?.recheck ?? ''}',
              style: grey,
            ),
          ),
      ],
    );
  }
}

/// O que o laudo traz além dos teores de troca. Só leitura: para corrigir, confira no PDF.
class OtherResultsBlock extends StatelessWidget {
  const OtherResultsBlock({super.key, required this.layer});

  final SoilLayer layer;

  @override
  Widget build(BuildContext context) {
    final items = otherResults(layer);
    if (items.isEmpty) return const SizedBox.shrink();
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Demais resultados do laudo'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final (label, value) in items) DetailLine(label: label, value: value)],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- classes pelo manual ----

/// Ca, Mg, K, V% e m% da camada nas classes do manual da região. A classificação
/// é do backend, com os teores salvos; aqui se mostra a escala, o motivo quando
/// não há classe e o que foi assumido. Recarrega quando [revision] muda (após salvar).
class LayerClassesSurface extends StatefulWidget {
  const LayerClassesSurface({
    super.key,
    required this.repository,
    required this.analysisId,
    required this.layerId,
    required this.revision,
    required this.stale,
  });

  final SoilReviewRepository repository;
  final int analysisId;
  final int layerId;
  final int revision;
  final bool stale;

  @override
  State<LayerClassesSurface> createState() => _LayerClassesSurfaceState();
}

class _LayerClassesSurfaceState extends State<LayerClassesSurface> {
  LayerInterpretation? _data;
  Object? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LayerClassesSurface old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision || old.layerId != widget.layerId) _load();
  }

  Future<void> _load() async {
    final id = ++_request;
    setState(() => _error = null);
    try {
      final data = await widget.repository.interpretation(widget.analysisId, widget.layerId);
      if (!mounted || id != _request) return;
      setState(() => _data = data);
    } on Exception catch (e) {
      if (!mounted || id != _request) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final data = _data;
    final children = <Widget>[];
    if (widget.stale) {
      children.add(const AppAlert(
        kind: AlertKind.info,
        message: 'Mostra os valores salvos. Salve para classificar de novo com o que você alterou.',
      ));
    }
    if (_error != null) {
      children.add(AppAlert(
        message: errorText(_error!, 'Não foi possível carregar as classes desta camada.'),
        actionLabel: 'Tentar de novo',
        onAction: _load,
      ));
    } else if (data == null) {
      children.add(const Skeleton(height: 72, radius: 10));
    } else {
      children.addAll(_loaded(context, data, grey));
    }
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Classes pelo manual da região'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (data?.manual != null) ...[
                  Text('Manual: ${data!.manual}', style: texts.bodySmall),
                  const SizedBox(height: 12),
                ],
                for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _loaded(BuildContext context, LayerInterpretation data, TextStyle? grey) {
    const indices = {'BASE_SATURATION', 'ALUMINUM_SATURATION'};
    // O que o laudo não traz vira uma frase só; V% e m% ficam, porque o motivo importa.
    final missing = [
      for (final a in data.attributes)
        if (!a.available && a.value == null && !indices.contains(a.attribute)) a,
    ];
    final listed = [for (final a in data.attributes) if (!missing.contains(a)) a];
    final reasons = {for (final a in listed) a.reason};
    final singleReason = listed.isNotEmpty && listed.every((a) => !a.available) && reasons.length == 1
        ? reasons.first
        : null;
    final notBrought = missing.isEmpty
        ? null
        : Text('O laudo não traz ${_joinAnd([for (final a in missing) a.label])}.', style: grey);
    final assumptions = {for (final a in data.attributes) ...a.assumptions}.toList();

    if (singleReason != null) {
      return [
        Text('Sem classe nesta camada. $singleReason', style: Theme.of(context).textTheme.bodyMedium),
        ?notBrought,
      ];
    }
    return [
      for (var i = 0; i < listed.length; i++) ...[
        if (i > 0) const Divider(height: 8),
        _ClassRow(item: listed[i]),
      ],
      ?notBrought,
      if (assumptions.isNotEmpty) _Assumptions(items: assumptions),
    ];
  }
}

String _joinAnd(List<String> items) =>
    items.length <= 1 ? items.join() : '${items.sublist(0, items.length - 1).join(', ')} e ${items.last}';

class _ClassRow extends StatelessWidget {
  const _ClassRow({required this.item});

  final AttributeClass item;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final value = item.value;
    final valueText = value == null
        ? 'Sem valor no laudo'
        : item.unitSymbol == null || item.unitSymbol!.isEmpty
            ? formatReviewNumber(value, maxDecimals: 2)
            : item.unitSymbol == '%'
                ? '${formatReviewNumber(value, maxDecimals: 2)}%'
                : '${formatReviewNumber(value, maxDecimals: 2)} ${item.unitSymbol}';
    return Semantics(
      container: true,
      label: item.label,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.label, style: texts.titleMedium),
            Text(valueText, style: grey?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: 4),
            if (item.available) ...[
              Text(item.className ?? '', style: texts.titleSmall),
              const SizedBox(height: 4),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  // Sem cor de bom ou ruim de propósito: "Alto" é bom no cálcio e ruim no m%.
                  ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < item.scale.length; i++)
                          Container(
                            width: 16,
                            height: 6,
                            margin: const EdgeInsets.only(right: 2),
                            decoration: BoxDecoration(
                              color: i + 1 == item.position ? AppColors.texto : AppColors.divisoria,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text('${item.position}ª de ${item.scale.length} classes', style: grey),
                ],
              ),
            ] else
              Text('Sem classe', style: texts.bodyMedium?.copyWith(color: AppColors.textoSecundario)),
            if ((item.available ? item.source : item.reason) != null) ...[
              const SizedBox(height: 4),
              Text((item.available ? item.source : item.reason)!, style: grey),
            ],
          ],
        ),
      ),
    );
  }
}

class _Assumptions extends StatelessWidget {
  const _Assumptions({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.apoio60, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.info, size: 14, color: AppColors.textoSecundario),
              const SizedBox(width: 6),
              Expanded(child: Text('O que foi assumido', style: texts.labelLarge)),
            ],
          ),
          const SizedBox(height: 4),
          for (final a in items)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(a, style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario)),
            ),
        ],
      ),
    );
  }
}

// ---- ligação da amostra ----

const _sampleLayers = [
  ('0-20', '0 a 20 cm', 0, 20),
  ('0-10', '0 a 10 cm (plantio direto)', 0, 10),
  ('20-40', '20 a 40 cm', 20, 40),
];

/// De qual talhão é esta amostra. O laboratório entrega amostras de vários
/// talhões no mesmo PDF; ligar leva a amostra para o talhão dela. Quando o laudo
/// não imprime a profundidade, ela é informada aqui.
class SampleLinkSurface extends StatefulWidget {
  const SampleLinkSurface({super.key, required this.layer, required this.fields, required this.onLink});

  final SoilLayer layer;
  final List<LinkableField> fields;
  final Future<void> Function(int? fieldId, int? depthFrom, int? depthTo) onLink;

  @override
  State<SampleLinkSurface> createState() => _SampleLinkSurfaceState();
}

class _SampleLinkSurfaceState extends State<SampleLinkSurface> {
  late int? _fieldId = widget.layer.fieldId;
  late String? _depth = widget.layer.depthFromLink ? '${widget.layer.depthFromCm}-${widget.layer.depthToCm}' : null;
  bool _saving = false;
  String? _error;

  bool get _printedDepth => widget.layer.depthFromCm != null && !widget.layer.depthFromLink;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final chosen = _sampleLayers.where((c) => c.$1 == _depth).firstOrNull;
    try {
      await widget.onLink(_fieldId, !_printedDepth ? chosen?.$3 : null, !_printedDepth ? chosen?.$4 : null);
      if (!mounted) return;
      setState(() => _saving = false);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar a ligação.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final grey = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final fieldName = widget.fields.where((f) => f.id == _fieldId).firstOrNull?.name;
    final depthLabel = _sampleLayers.where((c) => c.$1 == _depth).firstOrNull?.$2;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSection(
            number: 1,
            title: 'De qual talhão é esta amostra?',
            description: 'Sem ligação, a amostra fica fora dos cálculos.',
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[FormErrorAlert(message: _error!), const SizedBox(height: 12)],
                const FieldLabel('Talhão'),
                FieldBox(
                  key: const Key('link-field'),
                  text: fieldName ?? 'Sem ligação',
                  placeholder: fieldName == null,
                  icon: LucideIcons.chevronsUpDown,
                  onTap: () async {
                    final picked = await showChoiceSheet<int>(
                      context,
                      title: 'Talhão da amostra',
                      options: [(-1, 'Sem ligação'), for (final f in widget.fields) (f.id, f.name)],
                      current: _fieldId ?? -1,
                    );
                    if (picked != null) setState(() => _fieldId = picked == -1 ? null : picked);
                  },
                ),
                const SizedBox(height: 16),
                const FieldLabel('Camada amostrada'),
                if (_printedDepth)
                  Text('O laudo já informa a profundidade desta amostra.', style: grey)
                else ...[
                  FieldBox(
                    key: const Key('link-depth'),
                    text: depthLabel ?? 'Não informada',
                    placeholder: depthLabel == null,
                    icon: LucideIcons.chevronsUpDown,
                    onTap: () async {
                      final picked = await showChoiceSheet<String>(
                        context,
                        title: 'Camada amostrada',
                        options: [('', 'Não informada'), for (final c in _sampleLayers) (c.$1, c.$2)],
                        current: _depth ?? '',
                      );
                      if (picked != null) setState(() => _depth = picked.isEmpty ? null : picked);
                    },
                  ),
                  const SizedBox(height: 6),
                  Text('Com 0 a 20 cm, o diagnóstico também calcula a calagem.', style: grey),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('link-save'),
                  onPressed: _saving ? null : _save,
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(LucideIcons.link2, size: 16),
                  label: Text(_saving ? 'Salvando...' : 'Salvar ligação'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- adubação ----

/// Adubação de soja ou milho da camada pelo manual da região. A dose é do
/// backend, a partir das classes de P e K; aqui só se pede o que o manual
/// precisa e o laudo não traz.
class FertilizationSurface extends StatefulWidget {
  const FertilizationSurface({super.key, required this.repository, required this.analysisId, required this.layerId});

  final SoilReviewRepository repository;
  final int analysisId;
  final int layerId;

  @override
  State<FertilizationSurface> createState() => _FertilizationSurfaceState();
}

const _orders = [('', '1º cultivo'), ('SECOND', '2º cultivo')];
const _previousCrops = [
  ('', 'Não informada'),
  ('LEGUME', 'Leguminosa (soja, feijão)'),
  ('MIXED_OR_FALLOW', 'Consorciação ou pousio'),
  ('GRASS', 'Gramínea (milho, aveia, trigo)'),
];

class _FertilizationSurfaceState extends State<FertilizationSurface> {
  final _form = GlobalKey<FormState>();
  final _yield = TextEditingController();
  String _order = '';
  String _previous = '';
  bool _busy = false;
  Object? _error;
  Fertilization? _result;

  @override
  void dispose() {
    _yield.dispose();
    super.dispose();
  }

  Future<void> _calculate() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.fertilization(
        widget.analysisId,
        widget.layerId,
        FertilizationRequest(
          expectedYield: parseDecimal(_yield.text)!,
          croppingOrder: _order.isEmpty ? null : _order,
          previousCrop: _previous.isEmpty ? null : _previous,
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Widget _choice(String label, String keyName, List<(String, String)> options, String value, ValueChanged<String> set,
      {String? help}) {
    final current = options.firstWhere((o) => o.$1 == value).$2;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(label),
          FieldBox(
            key: Key(keyName),
            text: current,
            icon: LucideIcons.chevronsUpDown,
            onTap: () async {
              final picked = await showChoiceSheet<String>(context, title: label, options: options, current: value);
              if (picked != null) set(picked);
            },
          ),
          if (help != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(help, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final result = _result;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Adubação recomendada'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FieldLabel('Produtividade esperada (t/ha)'),
                  AppTextField(
                    key: const Key('fert-yield'),
                    controller: _yield,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    validator: (text) {
                      final v = parseDecimal(text);
                      if (v == null) return 'Informe a produtividade esperada, em t/ha.';
                      // O cálculo no aparelho não valida: a regra do servidor (0,1 a 30 t/ha) é conferida aqui.
                      return FertilizationRequest.violation(v);
                    },
                  ),
                  const SizedBox(height: 16),
                  _choice('Cultivo depois da análise', 'fert-order', _orders, _order, (v) => setState(() => _order = v),
                      help: 'Só o manual do RS e de SC usa.'),
                  _choice('Cultura antecedente (milho)', 'fert-previous', _previousCrops, _previous,
                      (v) => setState(() => _previous = v)),
                  if (_error != null) ...[
                    FormErrorAlert(message: errorText(_error!, 'Não foi possível calcular a adubação.')),
                    const SizedBox(height: 12),
                  ],
                  OutlinedButton.icon(
                    key: const Key('fert-calculate'),
                    onPressed: _busy ? null : _calculate,
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    icon: const Icon(LucideIcons.sprout, size: 16),
                    label: Text(_busy ? 'Calculando...' : 'Calcular adubação'),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: 16),
                    if (result.manual != null)
                      Text('${result.cropLabel == null ? 'Manual' : '${result.cropLabel}, pelo manual'}: ${result.manual}',
                          style: texts.bodySmall),
                    for (final dose in result.doses) ...[
                      const Divider(height: 24),
                      Text(dose.nutrientLabel, style: texts.titleMedium),
                      Text(dose.stage, style: grey),
                      const SizedBox(height: 2),
                      Text(
                        doseText(dose),
                        style: texts.titleSmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: dose.minimum == null ? AppColors.textoSecundario : AppColors.texto,
                        ),
                      ),
                      if ((dose.reason ?? [dose.note, dose.source].whereType<String>().join(' ')).isNotEmpty)
                        Text(dose.reason ?? [dose.note, dose.source].whereType<String>().join(' '), style: grey),
                    ],
                    if (result.assumptions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _Assumptions(items: result.assumptions),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
