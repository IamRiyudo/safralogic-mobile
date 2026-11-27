import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart';
import '../common/error_text.dart';
import '../field/field_form_page.dart';
import '../field/field_page.dart';
import '../map/farm_location_page.dart';
import '../map/farm_map.dart';
import '../producers/producer_models.dart';
import '../producers/producers_repository.dart';
import '../registers/load_state.dart';
import '../registers/paged_surface.dart';
import 'farm_form_page.dart';
import 'farm_models.dart';
import 'farms_repository.dart';
import 'weather/farm_forecast_card.dart';
import 'weather/farm_forecast_repository.dart';

/// Ficha da fazenda (`FazendaDetalhePage` do web): dados, localização com
/// mapa, editar, excluir e os talhões dela com "Novo talhão".
class FarmPage extends StatefulWidget {
  const FarmPage({super.key, required this.farmId, this.farms, this.producers, this.tileProvider, this.forecast});

  final int farmId;
  final FarmsRepository? farms;
  final ProducersRepository? producers;

  /// Troca a previsão do tempo nos testes.
  final FarmForecastRepository? forecast;

  /// Troca os tiles do mapa nos testes.
  final TileProvider? tileProvider;

  @override
  State<FarmPage> createState() => _FarmPageState();
}

class _FarmPageState extends State<FarmPage> {
  late FarmsRepository _repo;
  late ProducersRepository _producers;
  late FarmForecastRepository _forecast;
  late PagedList<Field> _fields;
  Loaded<FarmDetails> _state = const Loaded.loading();
  Loaded<Producer> _owner = const Loaded.loading();
  String? _actionError;
  bool _busy = false;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.farms ?? FarmsRepository(AppScope.of(context).local);
    _producers = widget.producers ?? ProducersRepository(AppScope.of(context).local);
    _forecast = widget.forecast ?? _defaultForecast(context);
    _fields = PagedList<Field>(_repo.fieldsLoader(widget.farmId));
    _load();
  }

  FarmForecastRepository _defaultForecast(BuildContext context) {
    final scope = AppScope.of(context);
    return FarmForecastRepository(scope.api.dio, scope.local);
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final farm = await _repo.find(widget.farmId);
      if (!mounted) return;
      setState(() => _state = Loaded.value(farm));
      _fields.refresh();
      try {
        final owner = await _producers.find(farm.producerId);
        if (mounted) setState(() => _owner = Loaded.value(owner));
      } on Exception catch (e) {
        if (mounted) setState(() => _owner = Loaded.failed(e));
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _state = Loaded.failed(e));
    }
  }

  Future<void> _edit(FarmDetails f) async {
    final saved = await Navigator.of(context).push<FarmDetails>(
      MaterialPageRoute(builder: (_) => FarmFormPage(farm: f, farms: widget.farms)),
    );
    if (saved == null || !mounted) return;
    setState(() => _state = Loaded.value(saved));
  }

  Future<void> _editLocation(FarmDetails f) async {
    final saved = await Navigator.of(context).push<FarmDetails>(
      MaterialPageRoute(builder: (_) => FarmLocationPage(farm: f, repository: widget.farms)),
    );
    if (saved != null && mounted) setState(() => _state = Loaded.value(saved));
  }

  Future<void> _delete(FarmDetails f) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Excluir fazenda',
      message:
          'Excluir ${f.name} apaga também os talhões e tudo o que foi registrado neles. Não dá para desfazer.',
      confirmLabel: 'Excluir fazenda',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    final toast = AppToast.of(context);
    try {
      await _repo.delete(f.id);
      if (!mounted) return;
      toast.show('Fazenda excluída', description: f.name);
      if (mounted) Navigator.of(context).pop();
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionError = errorText(e, 'Não foi possível excluir a fazenda.');
        });
      }
    }
  }

  Future<void> _newField(FarmDetails f) async {
    final saved = await openFieldForm(context, fixedFarm: f);
    if (saved != null) {
      await _fields.refresh();
      await _reloadFarm();
    }
  }

  Future<void> _openField(Field field) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => FieldPage(fieldId: field.id)),
    );
    if (!mounted) return;
    await _fields.refresh();
    await _reloadFarm();
  }

  /// Atualiza só a contagem de talhões, sem piscar a ficha.
  Future<void> _reloadFarm() async {
    try {
      final farm = await _repo.find(widget.farmId);
      if (mounted) setState(() => _state = Loaded.value(farm));
    } on Exception {
      // Mantém o que já está na tela; a lista de talhões já mostra o seu erro.
    }
  }

  @override
  Widget build(BuildContext context) {
    final farm = _state.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Fazenda')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: farm == null
              ? loadingOrFailure(
                  context,
                  _state,
                  noun: 'fazenda',
                  retry: _load,
                  onBack: () => Navigator.of(context).maybePop(),
                )
              : _content(farm),
        ),
      ),
    );
  }

  List<Widget> _content(FarmDetails f) {
    final owner = _owner.value;
    return [
      PageHeader(title: f.name),
      const SizedBox(height: 16),
      if (_actionError != null) ...[
        AppAlert(message: _actionError!),
        const SizedBox(height: 16),
      ],
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _edit(f),
              icon: const Icon(LucideIcons.pencil, size: 16),
              label: const Text('Editar'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _delete(f),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.erroForte,
                side: const BorderSide(color: AppColors.erro),
              ),
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: const Text('Excluir'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SurfaceTitle('Dados'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  DetailLine(
                    label: 'Produtor',
                    value: owner?.name ??
                        (_owner.isLoading ? 'Carregando…' : 'Não deu para carregar o produtor'),
                  ),
                  DetailLine(label: 'Cidade', value: f.city),
                  DetailLine(label: 'Estado', value: f.state),
                  DetailLine(label: 'Talhões', value: '${f.fieldCount}'),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      _locationBox(f),
      const SizedBox(height: 32),
      ListenableBuilder(
        listenable: _fields,
        builder: (context, _) => SectionBlock(
          title: 'Talhões',
          count: _fields.total,
          child: PagedSurface<Field>(
            list: _fields,
            noun: 'talhões',
            header: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () => _newField(f),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Novo talhão'),
              ),
            ),
            empty: const EmptyState(
              icon: LucideIcons.landPlot,
              title: 'Nenhum talhão ainda',
              message: 'O talhão é onde acontecem as visitas, as operações e os laudos.',
            ),
            itemBuilder: (context, field) => ListRow(
              title: field.identification,
              subtitle: field.currentCrop ?? 'Sem cultura',
              onTap: () => _openField(field),
              meta: StatusBadge(field.area == null ? 'Área não informada' : '${formatNumber(field.area)} ha'),
            ),
          ),
        ),
      ),
      const SizedBox(height: 32),
      FarmForecastCard(farmId: f.id, repository: _forecast),
    ];
  }

  Widget _locationBox(FarmDetails f) {
    final point = f.hasLocation ? LatLng(f.latitude!, f.longitude!) : null;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SurfaceTitle('Localização'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: StatusBadge(
                    point == null ? 'Sem localização' : 'Localização definida',
                    tone: point == null ? BadgeTone.neutral : BadgeTone.success,
                    icon: point == null ? LucideIcons.mapPinOff : LucideIcons.circleCheck,
                  ),
                ),
                if (point != null) ...[
                  const SizedBox(height: 12),
                  FarmMap(point: point, stateCode: f.state, tileProvider: widget.tileProvider),
                  const SizedBox(height: 8),
                  DetailLine(label: 'Latitude', value: formatCoordinate(point.latitude)),
                  DetailLine(label: 'Longitude', value: formatCoordinate(point.longitude)),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _editLocation(f),
                  icon: Icon(point == null ? LucideIcons.mapPin : LucideIcons.pencil, size: 16),
                  label: Text(point == null ? 'Marcar localização' : 'Editar localização'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
