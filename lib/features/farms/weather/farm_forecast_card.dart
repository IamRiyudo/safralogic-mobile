import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alert.dart';
import '../../../core/widgets/surface.dart';
import 'farm_forecast_controller.dart';
import 'farm_forecast_models.dart';
import 'farm_forecast_repository.dart';

const _openMeteoUrl = 'https://open-meteo.com';
const _licenceUrl = 'https://creativecommons.org/licenses/by/4.0/';

Future<void> _launch(String url) async {
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

/// Previsão de 16 dias na ficha da fazenda (`PrevisaoDoTempo` do web): um bloco por
/// dia, cada medida com o seu rótulo, e a faixa "Dias 8 a 16: menos confiável". O
/// crédito ao Open-Meteo (licença CC BY 4.0) fica sempre no pé da caixa. Sem sinal,
/// mostra a última previsão guardada no aparelho, dizendo que é ela.
class FarmForecastCard extends StatefulWidget {
  const FarmForecastCard({
    super.key,
    required this.farmId,
    this.repository,
    this.onOpenLink,
  });

  final int farmId;

  /// Troca nos testes; em produção sai do `AppScope`.
  final FarmForecastRepository? repository;

  /// Abre um endereço; só os testes passam.
  final Future<void> Function(String url)? onOpenLink;

  @override
  State<FarmForecastCard> createState() => _FarmForecastCardState();
}

class _FarmForecastCardState extends State<FarmForecastCard> {
  late final FarmForecastController _controller;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final scope = widget.repository == null ? AppScope.of(context) : null;
    final repo =
        widget.repository ??
        FarmForecastRepository(scope!.api.dio, scope.local);
    _controller = FarmForecastController(repo, farmId: widget.farmId)..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> Function(String) get _open => widget.onOpenLink ?? _launch;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Previsão do tempo',
      child: Surface(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final forecast = _controller.forecast;
            final updated = _controller.state == FarmForecastState.ready
                ? forecast?.fetchedText
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SurfaceTitle(
                  'Previsão do tempo',
                  trailing: updated == null
                      ? null
                      : Text(
                          updated,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textoSecundario),
                        ),
                ),
                _body(context),
                _Credit(onOpen: _open),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final retry = OutlinedButton.icon(
      onPressed: _controller.load,
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
      icon: const Icon(LucideIcons.rotateCw, size: 16),
      label: const Text('Tentar de novo'),
    );
    return switch (_controller.state) {
      FarmForecastState.loading => const _Loading(),
      FarmForecastState.offline => EmptyState(
        icon: LucideIcons.wifiOff,
        title: 'Sem conexão',
        message: 'A previsão vem do servidor e ainda não há uma guardada neste aparelho. Conecte-se e tente de novo.',
        action: retry,
      ),
      FarmForecastState.failed => EmptyState(
        icon: LucideIcons.cloudOff,
        title: 'Não deu para carregar a previsão',
        message: 'O servidor não respondeu. Tente de novo em instantes.',
        action: retry,
      ),
      FarmForecastState.unavailable => EmptyState(
        icon: LucideIcons.cloudOff,
        title: 'Previsão indisponível',
        message:
            _controller.forecast?.reason ??
            'O provedor de previsão não respondeu.',
        action: retry,
      ),
      FarmForecastState.noDays => EmptyState(
        icon: LucideIcons.cloudOff,
        title: 'Sem dias de previsão para esta fazenda',
        message: 'O provedor não devolveu nenhum dia agora.',
        action: retry,
      ),
      FarmForecastState.ready => _Days(
        forecast: _controller.forecast!,
        retry: retry,
      ),
    };
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Carregando a previsão',
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var i = 0; i < 5; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            const Skeleton(height: 24),
          ],
        ],
      ),
    ),
  );
}

class _Days extends StatelessWidget {
  const _Days({required this.forecast, required this.retry});

  final FarmForecast forecast;
  final Widget retry;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (forecast.fromDevice)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.divisoria)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sem conexão. Esta é a última previsão guardada neste aparelho.',
                  style: texts.bodySmall?.copyWith(
                    color: AppColors.textoSecundario,
                  ),
                ),
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerLeft, child: retry),
              ],
            ),
          ),
        for (var i = 0; i < forecast.reliableDays.length; i++)
          _DayBlock(
            day: forecast.reliableDays[i],
            last: i == forecast.reliableDays.length - 1,
          ),
        if (forecast.lessReliableDays.isNotEmpty) ...[
          Container(
            height: 40,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              color: AppColors.apoio60,
              border: Border.symmetric(
                horizontal: BorderSide(color: AppColors.divisoria),
              ),
            ),
            child: Text(
              'Dias 8 a 16: menos confiável',
              style: texts.titleSmall?.copyWith(color: AppColors.texto),
            ),
          ),
          for (var i = 0; i < forecast.lessReliableDays.length; i++)
            _DayBlock(
              day: forecast.lessReliableDays[i],
              last: i == forecast.lessReliableDays.length - 1,
            ),
        ],
      ],
    );
  }
}

/// Um dia: o nome do dia e, embaixo, uma linha por medida (rótulo à esquerda, valor
/// à direita), a mesma geometria do web no celular.
class _DayBlock extends StatelessWidget {
  const _DayBlock({required this.day, required this.last});

  final FarmForecastDay day;

  /// O último de cada grupo não leva filete embaixo: a faixa ou o crédito já tem.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.divisoria)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(day.dayLabel, style: texts.titleMedium),
          ),
          _Measure(label: 'Chuva', value: day.rainText),
          _Measure(label: 'Mín./Máx.', value: day.temperatureText),
          _Measure(label: 'Vento', value: day.windText),
          _Measure(label: 'Umidade', value: day.humidityText),
        ],
      ),
    );
  }
}

class _Measure extends StatelessWidget {
  const _Measure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    // O traço fala "sem dado": lido sozinho ele não diz nada.
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label: ${value.replaceAll('—', 'sem dado')}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              label,
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: texts.bodyLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Dados: Open-Meteo, licença CC BY 4.0": a licença CC BY 4.0 pede o nome da fonte
/// e o link da licença. Cada link tem 44 px de altura, como no web.
class _Credit extends StatelessWidget {
  const _Credit({required this.onOpen});

  final Future<void> Function(String url) onOpen;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textoSecundario);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divisoria)),
      ),
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            const TextSpan(text: 'Dados: '),
            _link('Open-Meteo', _openMeteoUrl, style),
            const TextSpan(text: ', licença '),
            _link('CC BY 4.0', _licenceUrl, style),
          ],
        ),
      ),
    );
  }

  InlineSpan _link(String label, String url, TextStyle? style) => WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Semantics(
      link: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onOpen(url),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            widthFactor: 1,
            child: Text(
              label,
              style: style?.copyWith(
                color: AppColors.marca,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.marca,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
