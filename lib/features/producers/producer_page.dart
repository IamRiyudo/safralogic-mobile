import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../farms/farm_form_page.dart';
import '../farms/farm_models.dart';
import '../farms/farm_page.dart';
import '../farms/farm_row.dart';
import '../farms/farms_repository.dart';
import '../field/field_situation.dart';
import '../registers/agenda_refresh.dart';
import '../registers/load_state.dart';
import '../registers/paged_surface.dart';
import 'producer_form_page.dart';
import 'producer_models.dart';
import 'producers_repository.dart';

/// Ficha do produtor (`ProdutorDetalhePage` do web): contato, editar, excluir
/// e as fazendas dele, paginadas, com "Nova fazenda".
class ProducerPage extends StatefulWidget {
  const ProducerPage({super.key, required this.producerId, this.repository, this.farms});

  final int producerId;
  final ProducersRepository? repository;
  final FarmsRepository? farms;

  @override
  State<ProducerPage> createState() => _ProducerPageState();
}

class _ProducerPageState extends State<ProducerPage> {
  late ProducersRepository _repo;
  late FarmsRepository _farms;
  late PagedList<FarmDetails> _farmList;
  Loaded<Producer> _state = const Loaded.loading();
  String? _actionError;
  bool _busy = false;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repo = widget.repository ?? ProducersRepository(dio: AppScope.of(context).api.dio);
    _farms = widget.farms ?? FarmsRepository(dio: AppScope.of(context).api.dio);
    _farmList = PagedList<FarmDetails>(_farms.loader(producerId: widget.producerId));
    _load();
  }

  @override
  void dispose() {
    _farmList.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await _repo.find(widget.producerId);
      if (!mounted) return;
      setState(() => _state = Loaded.value(p));
      await _farmList.refresh();
    } on Exception catch (e) {
      if (mounted) setState(() => _state = Loaded.failed(e));
    }
  }

  Future<void> _edit(Producer p) async {
    final saved = await Navigator.of(context).push<Producer>(
      MaterialPageRoute(builder: (_) => ProducerFormPage(producer: p, repository: widget.repository)),
    );
    if (saved != null && mounted) setState(() => _state = Loaded.value(saved));
  }

  Future<void> _delete(Producer p) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Excluir produtor',
      message:
          'Excluir ${p.name} apaga também as fazendas, os talhões e tudo o que foi registrado neles. Não dá para desfazer.',
      confirmLabel: 'Excluir produtor',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    final toast = AppToast.of(context);
    try {
      await _repo.delete(p.id);
      if (!mounted) return;
      await refreshAgenda(context);
      toast.show('Produtor excluído', description: p.name);
      if (mounted) Navigator.of(context).pop();
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionError = errorText(e, 'Não foi possível excluir o produtor.');
        });
      }
    }
  }

  Future<void> _newFarm(Producer p) async {
    final saved = await Navigator.of(context).push<FarmDetails>(
      MaterialPageRoute(
        builder: (_) => FarmFormPage(fixedProducer: p, farms: widget.farms),
      ),
    );
    if (saved != null) {
      await _farmList.refresh();
      if (mounted) await refreshAgenda(context);
    }
  }

  Future<void> _openFarm(FarmDetails f) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => FarmPage(farmId: f.id, farms: widget.farms, producers: widget.repository)),
    );
    if (mounted) await _farmList.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final producer = _state.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Produtor')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: producer == null
              ? loadingOrFailure(
                  context,
                  _state,
                  noun: 'produtor',
                  retry: _load,
                  onBack: () => Navigator.of(context).maybePop(),
                )
              : _content(producer),
        ),
      ),
    );
  }

  List<Widget> _content(Producer p) {
    return [
      PageHeader(title: p.name, subtitle: plural(p.farmCount, 'fazenda', 'fazendas')),
      const SizedBox(height: 16),
      if (_actionError != null) ...[
        AppAlert(message: _actionError!),
        const SizedBox(height: 16),
      ],
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _edit(p),
              icon: const Icon(LucideIcons.pencil, size: 16),
              label: const Text('Editar'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _delete(p),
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
            const SurfaceTitle('Contato'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  DetailLine(label: 'E-mail', value: p.email.isEmpty ? 'Não informado' : p.email),
                  DetailLine(label: 'WhatsApp', value: p.whatsapp ?? 'Não informado'),
                  DetailLine(label: 'Documento', value: p.documentLabel),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 32),
      ListenableBuilder(
        listenable: _farmList,
        builder: (context, _) => SectionBlock(
          title: 'Fazendas',
          count: _farmList.total,
          child: PagedSurface<FarmDetails>(
            list: _farmList,
            noun: 'fazendas',
            header: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () => _newFarm(p),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Nova fazenda'),
              ),
            ),
            empty: const EmptyState(
              icon: LucideIcons.landPlot,
              title: 'Nenhuma fazenda ainda',
              message: 'Cadastre a primeira fazenda deste produtor.',
            ),
            itemBuilder: (context, f) => FarmRow(farm: f, onTap: () => _openFarm(f)),
          ),
        ),
      ),
    ];
  }
}
