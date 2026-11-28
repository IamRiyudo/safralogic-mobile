import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alert.dart';
import '../../../core/widgets/list_rows.dart';
import '../../../core/widgets/surface.dart';
import '../../agenda/models.dart';
import '../../cycles/cycle_models.dart';
import '../field_point_page.dart';
import 'vigor_area_map.dart';
import 'vigor_chart.dart';
import 'vigor_controller.dart';
import 'vigor_legend.dart';
import 'vigor_models.dart';
import 'vigor_repository.dart';
import 'vigor_summary.dart';
import 'vigor_values_table.dart';

const _osmCopyrightUrl = 'https://www.openstreetmap.org/copyright';

Future<void> _launch(String url) async {
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

/// Aba "Vigor" do talhão (`PainelVigor` do web): NDVI e EVI lidos do satélite num
/// quadrado em volta do ponto do talhão, da safra atual contra a anterior. O gráfico
/// responde a uma pergunta ("a lavoura caiu?"), dita na frase em cima. Sem ponto do
/// talhão nem pergunta ao servidor: pede para marcar no mapa. O backend não
/// sincroniza o NDVI, então a leitura é online e, sem sinal, a aba escreve "Sem conexão".
class VigorTab extends StatefulWidget {
  const VigorTab({
    super.key,
    required this.field,
    this.farm,
    required this.repository,
    required this.loadCycles,
    this.onEditPoint,
    this.onOpenLink,
    this.tileProvider,
    this.pollInterval = const Duration(seconds: 6),
    this.today,
  });

  final Field field;
  final Farm? farm;

  /// Chega da ficha do talhão, que o monta com o cliente do app; os testes passam o deles.
  final VigorRepository repository;

  /// As safras do talhão, para o período do gráfico; a ficha lê do aparelho.
  final Future<List<Cycle>> Function() loadCycles;

  /// Abre a marcação do ponto; em produção, [FieldPointPage].
  final VoidCallback? onEditPoint;

  /// Abre um endereço; só os testes passam.
  final Future<void> Function(String url)? onOpenLink;
  final TileProvider? tileProvider;

  /// O dia de hoje para o fim do período; só os testes passam, para não depender do relógio.
  final DateTime? today;
  final Duration pollInterval;

  @override
  State<VigorTab> createState() => _VigorTabState();
}

class _VigorTabState extends State<VigorTab> {
  VigorController? _controller;
  VigorIndex _index = VigorIndex.ndvi;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && widget.field.hasLocation) _start();
  }

  @override
  void didUpdateWidget(VigorTab old) {
    super.didUpdateWidget(old);
    final moved =
        old.field.latitude != widget.field.latitude ||
        old.field.longitude != widget.field.longitude;
    if (moved) {
      // Ponto novo: o servidor lê tudo de novo e a contagem recomeça.
      _controller?.dispose();
      _controller = null;
      _started = false;
      if (widget.field.hasLocation) _start();
    }
  }

  Future<void> _start() async {
    _started = true;
    List<Cycle> cycles;
    try {
      cycles = await widget.loadCycles();
    } on Object {
      cycles = const [];
    }
    if (!mounted || !_started) return;
    final controller = VigorController(
      widget.repository,
      fieldId: widget.field.id,
      cycles: cycles,
      pollInterval: widget.pollInterval,
      today: widget.today,
    );
    setState(() => _controller = controller);
    controller.load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _editPoint() {
    final callback = widget.onEditPoint;
    if (callback != null) return callback();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FieldPointPage(field: widget.field, farm: widget.farm),
      ),
    );
  }

  Future<void> Function(String) get _open => widget.onOpenLink ?? _launch;

  @override
  Widget build(BuildContext context) {
    if (!widget.field.hasLocation) return _markPoint();
    final controller = _controller;
    if (controller == null) return const _Loading();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _body(context, controller),
    );
  }

  Widget _markPoint() => EmptyState(
    icon: LucideIcons.mapPinned,
    title: 'Marque o ponto do talhão no mapa',
    message: 'O vigor da lavoura vem do satélite e é lido no ponto que você marcar. Escolha um ponto dentro do talhão.',
    action: FilledButton.icon(
      onPressed: _editPoint,
      style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
      icon: const Icon(LucideIcons.mapPin, size: 16),
      label: const Text('Marcar ponto no mapa'),
    ),
  );

  Widget _retry(VigorController controller) => OutlinedButton.icon(
    onPressed: controller.retry,
    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
    icon: const Icon(LucideIcons.rotateCw, size: 16),
    label: const Text('Tentar de novo'),
  );

  Widget _body(BuildContext context, VigorController controller) {
    final retry = _retry(controller);
    return switch (controller.state) {
      VigorState.loading => const _Loading(),
      VigorState.noLocation => _markPoint(),
      VigorState.disabled => const EmptyState(
        icon: LucideIcons.satellite,
        title: 'O vigor da lavoura está desligado',
        message: 'Esta função foi desligada neste ambiente. Peça ao administrador do sistema para ligá-la.',
      ),
      VigorState.offline => _withEdit(
        EmptyState(
          icon: LucideIcons.wifiOff,
          title: 'Sem conexão',
          message: 'O vigor da lavoura vem do satélite e precisa de conexão. Conecte-se e tente de novo.',
          action: retry,
        ),
      ),
      VigorState.failed => _withEdit(
        EmptyState(
          icon: LucideIcons.cloudOff,
          title: 'Não deu para carregar o vigor da lavoura',
          message: 'O servidor não respondeu. Tente de novo em instantes.',
          action: retry,
        ),
      ),
      VigorState.unavailable => _withEdit(
        EmptyState(
          icon: LucideIcons.satellite,
          title: 'O satélite não respondeu agora',
          action: retry,
        ),
      ),
      VigorState.gaveUp => _withEdit(
        EmptyState(
          icon: LucideIcons.cloudOff,
          title: 'Algumas imagens não puderam ser lidas',
          message: 'O satélite não entregou as imagens deste período. Tente de novo em alguns minutos.',
          action: retry,
        ),
      ),
      VigorState.noImages => _withEdit(
        EmptyState(
          icon: LucideIcons.cloudOff,
          title: 'Nenhuma imagem de satélite neste período',
          message:
              'Não há imagens do satélite sobre o ponto do talhão entre ${formatDate(controller.series!.current!.start)} e ${formatDate(controller.series!.current!.end)}.',
        ),
      ),
      VigorState.reading => _withEdit(
        _Reading(period: controller.series!.current!),
      ),
      VigorState.ready => _withEdit(
        _Ready(
          controller: controller,
          field: widget.field,
          index: _index,
          onIndex: (i) => setState(() => _index = i),
          onOpenLink: _open,
          tileProvider: widget.tileProvider,
        ),
      ),
    };
  }

  /// A ação "Editar ponto do talhão" fica no alto de tudo que não é carregando.
  Widget _withEdit(Widget content) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: _editPoint,
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const Icon(LucideIcons.pencil, size: 16),
            label: const Text('Editar ponto do talhão'),
          ),
        ),
      ),
      content,
    ],
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Carregando o vigor da lavoura',
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(width: c.maxWidth * 2 / 3, height: 24),
            const SizedBox(height: 12),
            const Skeleton(height: 256),
          ],
        ),
      ),
    ),
  );
}

class _Reading extends StatelessWidget {
  const _Reading({required this.period});

  final VigorPeriod period;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Lendo as imagens do satélite: ${period.scenesRead} de ${period.scenesTotal}.',
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: AppColors.textoSecundario),
          ),
          const SizedBox(height: 12),
          const Skeleton(height: 256),
        ],
      ),
    ),
  );
}

class _Ready extends StatelessWidget {
  const _Ready({
    required this.controller,
    required this.field,
    required this.index,
    required this.onIndex,
    required this.onOpenLink,
    required this.tileProvider,
  });

  final VigorController controller;
  final Field field;
  final VigorIndex index;
  final ValueChanged<VigorIndex> onIndex;
  final Future<void> Function(String) onOpenLink;
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    final series = controller.series!;
    final current = oneImagePerDate(series.current!);
    final previous = series.previous == null
        ? null
        : oneImagePerDate(series.previous!);
    final sentence = vigorSentence(current, previous, index);
    final clear = clearImages(current);
    final last = clear.isEmpty ? null : clear.last;
    final name = index.name.toUpperCase();
    final pixels = (last ?? current.observations.last).pixels;
    final area = series.readingArea;
    final texts = Theme.of(context).textTheme;
    final meta = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final images = current.observations.length;
    final summary =
        '${sentence.title}. ${sentence.comparison == null ? '' : '${sentence.comparison}. '}'
        '$images ${images == 1 ? 'imagem' : 'imagens'} no período, ${clear.length} sem nuvem.';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sentence.title, style: texts.titleLarge),
                if (sentence.comparison case final comparison?)
                  Text(
                    comparison,
                    style: texts.bodyLarge?.copyWith(
                      color: AppColors.textoSecundario,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            container: true,
            label: 'Índice mostrado',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in VigorIndex.values)
                  Semantics(
                    button: true,
                    selected: index == option,
                    child: _IndexButton(
                      label: option.name.toUpperCase(),
                      selected: index == option,
                      onTap: () => onIndex(option),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          VigorChart(
            current: current,
            previous: previous,
            index: index,
            title: sentence.title,
            summary: summary,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 20,
            runSpacing: 4,
            children: [
              VigorLegendItem(
                kind: VigorMark.current,
                text: 'Atual, ${current.label}',
                style: meta,
              ),
              if (previous != null)
                VigorLegendItem(
                  kind: VigorMark.previous,
                  text: 'Anterior, ${previous.label}',
                  style: meta,
                ),
              VigorLegendItem(
                kind: VigorMark.cloudy,
                text: 'Com nuvem ou sombra, fora da leitura',
                style: meta,
              ),
            ],
          ),
          if (area != null) ...[
            const SizedBox(height: 16),
            VigorMapFrame(
              label:
                  'Mapa do quadrado de ${area.sideMeters.round()} m que o satélite leu em volta do ponto do talhão.',
              child: VigorAreaMap(
                area: area,
                point: LatLng(field.latitude ?? 0, field.longitude ?? 0),
                tileProvider: tileProvider,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text('Mapa: ', style: meta),
                _Link(
                  text: '© OpenStreetMap',
                  onTap: () => onOpenLink(_osmCopyrightUrl),
                ),
              ],
            ),
          ],
          if (current.partial && !controller.gaveUp) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                'Lendo as imagens do satélite: ${current.scenesRead} de ${current.scenesTotal}. O gráfico completa sozinho.',
                style: meta,
              ),
            ),
          ],
          if (current.partial && controller.gaveUp) ...[
            const SizedBox(height: 16),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Algumas imagens não puderam ser lidas. ', style: meta),
                _Link(text: 'Tentar de novo', onTap: controller.retry),
              ],
            ),
          ],
          // A DetailLine já traz 8 px de respiro em cima e embaixo (o web não tem na 1ª e na última).
          const SizedBox(height: 8),
          _Facts(
            source: _sourceText(series, area, pixels),
            images: '$images no período, ${clear.length} sem nuvem',
            last: last == null
                ? '—'
                : '${formatDate(last.date)}, $name ${formatFixed(last.value(index), 2)}',
          ),
          const SizedBox(height: 8),
          Text(
            'O NDVI vai de 0 a 1: perto de 0 é solo descoberto, acima de 0,6 é folhagem densa, e a soja no auge costuma passar de 0,8. O EVI é parecido, mas não satura em lavoura muito densa.',
            style: meta,
          ),
          const SizedBox(height: 16),
          VigorValuesTable(current: current, previous: previous),
        ],
      ),
    );
  }

  /// "Sentinel-2 L2A, média de 25 pixels de 10 m num quadrado de 50 m em volta do ponto".
  String _sourceText(VigorSeries series, VigorReadingArea? area, int pixels) {
    final source = series.source;
    if (area == null) {
      return '${source.name}, pixels de ${source.resolutionMeters} m';
    }
    final average = pixels > 0
        ? 'média de $pixels ${pixels == 1 ? 'pixel' : 'pixels'} de ${source.resolutionMeters} m'
        : 'pixels de ${source.resolutionMeters} m';
    return '${source.name}, $average num quadrado de ${area.sideMeters.round()} m em volta do ponto';
  }
}

class _IndexButton extends StatelessWidget {
  const _IndexButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style =
        (selected ? FilledButton.styleFrom : OutlinedButton.styleFrom)(
          minimumSize: const Size(0, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          textStyle: Theme.of(context).textTheme.labelLarge,
        );
    return selected
        ? FilledButton(onPressed: onTap, style: style, child: Text(label))
        : OutlinedButton(onPressed: onTap, style: style, child: Text(label));
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Align(
        widthFactor: 1,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.marca,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.marca,
          ),
        ),
      ),
    ),
  );
}

class _Facts extends StatelessWidget {
  const _Facts({
    required this.source,
    required this.images,
    required this.last,
  });

  final String source;
  final String images;
  final String last;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      DetailLine(label: 'Fonte', value: source),
      const _Rule(),
      DetailLine(label: 'Imagens', value: images),
      const _Rule(),
      DetailLine(label: 'Última sem nuvem', value: last),
    ],
  );
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, thickness: 1, color: AppColors.divisoria);
}

/// "Ver os valores em tabela": os mesmos números do gráfico, linha a linha.
