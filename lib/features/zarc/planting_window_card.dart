import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../operations/option_sheet.dart';
import 'decendium_ruler.dart';
import 'planting_window_controller.dart';
import 'planting_window_models.dart';
import 'planting_window_repository.dart';

/// Janela de plantio do ZARC na ficha do talhão (`JanelaDePlantio` do web): a
/// régua dos 36 decêndios com o risco de perda de cada um, para a cultura do
/// talhão, o município da fazenda e o grupo de solo. Marca hoje e o plantio
/// agendado. Nunca inventa: faltou cultura, município ou solo, diz o que falta e
/// o que fazer. Trocar o grupo de solo só consulta; não grava no talhão.
class PlantingWindowCard extends StatefulWidget {
  const PlantingWindowCard({
    super.key,
    required this.fieldId,
    this.plantingDate,
    this.onDefineCrop,
    this.onCheckFarm,
    this.repository,
    this.today,
  });

  final int fieldId;

  /// A data do próximo plantio agendado e ainda não feito, se houver.
  final DateTime? plantingDate;

  /// Abre a edição do talhão, onde se informa a cultura.
  final VoidCallback? onDefineCrop;

  /// Abre a fazenda, para conferir a cidade.
  final VoidCallback? onCheckFarm;

  /// Troca nos testes; em produção sai do `AppScope`.
  final PlantingWindowRepository? repository;

  /// Hoje; só os testes passam.
  final DateTime? today;

  @override
  State<PlantingWindowCard> createState() => _PlantingWindowCardState();
}

class _PlantingWindowCardState extends State<PlantingWindowCard> {
  late final PlantingWindowController _controller;
  bool _ready = false;
  String? _crop;
  int? _cycle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final repo =
        widget.repository ??
        PlantingWindowRepository(AppScope.of(context).api.dio);
    _controller = PlantingWindowController(repo, fieldId: widget.fieldId)
      ..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasData =>
      _controller.window?.status == PlantingWindowStatus.available;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Janela de plantio',
      child: Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SurfaceTitle('Janela de plantio'),
            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => Padding(
                // Os dados levam 8 px de respiro em cima e embaixo: 8 + 8 = 16 como no web.
                padding: EdgeInsets.fromLTRB(
                  16,
                  _hasData ? 8 : 16,
                  16,
                  _hasData ? 8 : 16,
                ),
                child: _body(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final window = _controller.window;
    final error = _controller.error;
    if (window == null && error == null) return const _Loading();
    if (window == null) {
      return isNetworkError(error!)
          ? EmptyState(
              icon: LucideIcons.wifiOff,
              title: 'Sem conexão',
              message: 'A janela de plantio vem do servidor. Conecte-se e tente de novo.',
              action: OutlinedButton(
                onPressed: _controller.load,
                child: const Text('Tentar de novo'),
              ),
            )
          : AppAlert(
              message: errorText(
                error,
                'Não deu para carregar a janela de plantio.',
              ),
              actionLabel: 'Tentar de novo',
              onAction: _controller.load,
            );
    }
    return switch (window.status) {
      PlantingWindowStatus.sourceNotLoaded => const EmptyState(
        icon: LucideIcons.searchX,
        title: 'A tabela do ZARC ainda não está disponível',
        message: 'Ela é carregada pelo administrador do sistema. Peça a ele para ativar a importação do ZARC.',
      ),
      PlantingWindowStatus.cropNotSet => EmptyState(
        icon: LucideIcons.sprout,
        title: 'Este talhão está sem cultura',
        message: 'Informe a cultura do talhão para ver em quais períodos o plantio tem menos risco.',
        action: widget.onDefineCrop == null
            ? null
            : OutlinedButton(
                onPressed: widget.onDefineCrop,
                child: const Text('Informar a cultura'),
              ),
      ),
      PlantingWindowStatus.cropNotZoned => EmptyState(
        icon: LucideIcons.searchX,
        title:
            'Sem janela de plantio para ${window.cropText ?? 'esta cultura'}',
        message: 'O sistema mostra a janela de soja, milho, feijão, trigo, algodão, arroz e café. Se a cultura é uma delas, confira como ela está escrita no talhão.',
        action: widget.onDefineCrop == null
            ? null
            : OutlinedButton(
                onPressed: widget.onDefineCrop,
                child: const Text('Conferir a cultura'),
              ),
      ),
      PlantingWindowStatus.municipalityNotFound => EmptyState(
        icon: LucideIcons.searchX,
        title: 'Não achamos o município da fazenda no ZARC',
        message: 'Confira o nome da cidade e a UF no cadastro da fazenda: o zoneamento é feito por município.',
        action: widget.onCheckFarm == null
            ? null
            : OutlinedButton(
                onPressed: widget.onCheckFarm,
                child: const Text('Conferir a fazenda'),
              ),
      ),
      PlantingWindowStatus.soilDataMissing => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            window.soilGapText,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          _SoilSelect(
            window: window,
            chosen: _controller.soilCode,
            onChosen: _controller.chooseSoil,
          ),
        ],
      ),
      PlantingWindowStatus.soilNotZonable => const EmptyState(
        icon: LucideIcons.mountain,
        title: 'O solo deste talhão não tem indicação no ZARC',
        message: 'A textura é arenosa demais: com menos de 10% de argila, ou água disponível abaixo de 0,34 mm por cm, o solo fica fora dos tipos e das classes do zoneamento, e o ZARC não publica janela de plantio para ele. Se a textura do laudo parece errada, confira o laudo de solo do talhão.',
      ),
      PlantingWindowStatus.noWindow => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'O ZARC não indica plantio de ${window.cropText ?? 'esta cultura'}'
            '${window.municipalityName == null ? '' : ' em ${window.municipalityName}, ${window.municipalityUf}'}'
            ' para este solo.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (window.soilOptions.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SoilSelect(
              window: window,
              chosen: _controller.soilCode,
              onChosen: _controller.chooseSoil,
            ),
          ],
        ],
      ),
      PlantingWindowStatus.available => _Available(
        window: window,
        today: widget.today ?? DateTime.now(),
        plantingDate: widget.plantingDate,
        soilCode: _controller.soilCode,
        onSoil: _controller.chooseSoil,
        crop: _crop,
        cycle: _cycle,
        onCrop: (c) => setState(() {
          _crop = c;
          _cycle = null;
        }),
        onCycle: (c) => setState(() => _cycle = c),
      ),
      PlantingWindowStatus.unknown => EmptyState(
        icon: LucideIcons.searchX,
        title: 'Janela de plantio indisponível',
        message: 'Atualize o app para ver este caso.',
        action: OutlinedButton(
          onPressed: _controller.load,
          child: const Text('Tentar de novo'),
        ),
      ),
    };
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Carregando a janela de plantio',
    child: const Column(
      children: [
        Skeleton(height: 24, width: 224),
        SizedBox(height: 12),
        Skeleton(height: 96),
      ],
    ),
  );
}

/// Campo de escolha (não é dado): rótulo em cima e a caixa de 48 px com a largura inteira,
/// texto numa linha só, que abre a folha de opções.
class _ChoiceField<T> extends StatelessWidget {
  const _ChoiceField({
    required this.label,
    required this.title,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.placeholder = 'Escolha',
    this.note,
  });

  final String label;
  final String title;
  final List<SheetOption<T>> options;
  final T? selected;
  final ValueChanged<T> onChanged;
  final String placeholder;

  /// Texto de apoio embaixo do campo; só quando é verdadeiro para o estado atual.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final current = options.where((o) => o.value == selected).firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
          ),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: '$label: ${current?.title ?? 'escolha'}',
            excludeSemantics: true,
            child: InkWell(
              key: ValueKey('field-$label'),
              borderRadius: BorderRadius.circular(AppRadii.field),
              onTap: () async {
                final picked = await showOptionSheet<T>(
                  context,
                  title: title,
                  options: options,
                  selected: selected,
                );
                if (picked != null) onChanged(picked);
              },
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.cartao,
                  border: Border.all(color: AppColors.bordaDeCampo),
                  borderRadius: BorderRadius.circular(AppRadii.field),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        current?.title ?? placeholder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: texts.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: current == null
                              ? AppColors.textoSecundario
                              : null,
                        ),
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: AppColors.textoSecundario,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 8),
            Text(
              note!,
              style: texts.bodySmall?.copyWith(
                color: AppColors.textoSecundario,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Grupo de solo: o do laudo (quando há) e os grupos da tábua. Só consulta.
class _SoilSelect extends StatelessWidget {
  const _SoilSelect({
    required this.window,
    required this.chosen,
    required this.onChosen,
  });

  static const fromReport = -1;

  final PlantingWindow window;
  final int? chosen;
  final Future<void> Function(int? code) onChosen;

  @override
  Widget build(BuildContext context) {
    final used = window.crops.isEmpty ? null : window.crops.first.soilGroup;
    final hasReport = window.soilSource == 'LAB_REPORT' && used != null;
    final options = <SheetOption<int>>[
      if (hasReport)
        SheetOption(value: fromReport, title: 'Do laudo: ${used.label}'),
      if (chosen != null && window.soilSource == 'INFORMED')
        const SheetOption(value: fromReport, title: 'Voltar ao do laudo'),
      for (final g in window.soilOptions)
        SheetOption(value: g.code, title: g.label),
    ];
    final selected = chosen ?? (hasReport ? fromReport : window.savedSoilCode);
    // O texto de apoio diz só o que é verdade: o que o servidor usou, ou que a escolha vale só nesta consulta.
    final note = selected == null
        ? null
        : chosen != null
        ? 'Escolhido por você, só para esta consulta; não muda o talhão.'
        : window.soilSource == null
        ? null
        : window.soilOriginText;
    return _ChoiceField<int>(
      label: 'Grupo de solo',
      title: 'Grupo de solo',
      placeholder: 'Escolha o grupo de solo',
      options: options,
      selected: selected,
      note: note,
      onChanged: (v) => onChosen(v == fromReport ? null : v),
    );
  }
}

class _Available extends StatelessWidget {
  const _Available({
    required this.window,
    required this.today,
    required this.plantingDate,
    required this.soilCode,
    required this.onSoil,
    required this.crop,
    required this.cycle,
    required this.onCrop,
    required this.onCycle,
  });

  final PlantingWindow window;
  final DateTime today;
  final DateTime? plantingDate;
  final int? soilCode;
  final Future<void> Function(int? code) onSoil;
  final String? crop;
  final int? cycle;
  final ValueChanged<String> onCrop;
  final ValueChanged<int> onCycle;

  @override
  Widget build(BuildContext context) {
    final culture =
        window.crops.where((c) => c.crop == crop).firstOrNull ??
        window.crops.first;
    final current =
        culture.cycles.where((c) => c.code == cycle).firstOrNull ??
        culture.cycles.first;
    final todayDecendium = decendiumOf(today);
    final plantingDecendium = plantingDate == null
        ? null
        : decendiumOf(plantingDate!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (window.crops.length > 1)
          _ChoiceField<String>(
            label: 'Cultura',
            title: 'Cultura do ZARC',
            options: [
              for (final c in window.crops)
                SheetOption(value: c.crop, title: c.crop),
            ],
            selected: culture.crop,
            onChanged: onCrop,
          )
        else
          DetailLine(label: 'Cultura', value: culture.crop),
        DetailLine(label: 'Município', value: window.municipalityText),
        _SoilSelect(window: window, chosen: soilCode, onChosen: onSoil),
        if (culture.cycles.length > 1)
          _ChoiceField<int>(
            label: 'Grupo da cultivar',
            title: 'Grupo da cultivar',
            options: [
              for (final c in culture.cycles)
                SheetOption(value: c.code, title: c.label),
            ],
            selected: current.code,
            onChanged: onCycle,
          )
        else
          DetailLine(label: 'Grupo da cultivar', value: current.label),
        DetailLine(label: 'Manejo', value: managementText(window.management)),
        const SizedBox(height: 12),
        DetailLine(label: 'Hoje', value: describeDecendium(todayDecendium)),
        DetailLine.child(
          label: 'Risco hoje',
          child: _RiskText(current.riskAt(todayDecendium)),
        ),
        if (plantingDate != null && plantingDecendium != null) ...[
          DetailLine(
            label: 'Plantio agendado',
            value: formatDate(plantingDate!),
          ),
          DetailLine(
            label: 'Decêndio do plantio',
            value: describeDecendium(plantingDecendium),
          ),
          DetailLine.child(
            label: 'Risco no plantio',
            child: _RiskText(current.riskAt(plantingDecendium)),
          ),
        ],
        const SizedBox(height: 20),
        DecendiumRuler(
          risks: current.risks,
          today: todayDecendium,
          planting: plantingDecendium,
        ),
        const SizedBox(height: 20),
        RiskLegend(withPlanting: plantingDecendium != null),
        const SizedBox(height: 20),
        DetailLine(
          label: 'Fonte',
          value:
              '${portariaText(culture.ordinance)}, ${safraText(culture.safra)}. Tábua de Risco do ZARC, Ministério da Agricultura e Pecuária, dados abertos.',
        ),
      ],
    );
  }
}

/// O risco do decêndio, escrito; sem indicação de plantio vem com ícone de alerta e a cor de aviso.
class _RiskText extends StatelessWidget {
  const _RiskText(this.risk);

  final int risk;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    if (risk != 0) return Text(riskSentence(risk), style: style);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            LucideIcons.triangleAlert,
            size: 16,
            color: AppColors.alertaForte,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            riskSentence(risk),
            style: style?.copyWith(color: AppColors.alertaForte),
          ),
        ),
      ],
    );
  }
}
