import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'planting_window_controller.dart';
import 'planting_window_details.dart';
import 'planting_window_fields.dart';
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
    required this.repository,
    this.today,
  });

  final int fieldId;

  /// A data do próximo plantio agendado e ainda não feito, se houver.
  final DateTime? plantingDate;

  /// Abre a edição do talhão, onde se informa a cultura.
  final VoidCallback? onDefineCrop;

  /// Abre a fazenda, para conferir a cidade.
  final VoidCallback? onCheckFarm;

  /// A ficha do talhão monta com o cliente do app; os testes passam o deles.
  final PlantingWindowRepository repository;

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
    _controller = PlantingWindowController(
      widget.repository,
      fieldId: widget.fieldId,
    )..load();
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
          SoilSelect(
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
            SoilSelect(
              window: window,
              chosen: _controller.soilCode,
              onChosen: _controller.chooseSoil,
            ),
          ],
        ],
      ),
      PlantingWindowStatus.available => PlantingWindowDetails(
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
